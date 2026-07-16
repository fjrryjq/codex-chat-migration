[CmdletBinding()]
param(
    [ValidateSet('Backup', 'Restore')]
    [string]$Mode = 'Backup',

    [string]$DestinationRoot = $PSScriptRoot,

    [string]$Source,

    [string]$CodexHome,

    [switch]$Force,

    [switch]$SkipRollback,

    [string]$RollbackParent
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0

function Get-CodexHome {
    param([string]$RequestedPath)

    if (-not [string]::IsNullOrWhiteSpace($RequestedPath)) {
        return [System.IO.Path]::GetFullPath($RequestedPath)
    }

    if (-not [string]::IsNullOrWhiteSpace($env:CODEX_HOME)) {
        return [System.IO.Path]::GetFullPath($env:CODEX_HOME)
    }

    return Join-Path $HOME '.codex'
}

function Assert-CodexStopped {
    $blocking = @(
        Get-Process -ErrorAction SilentlyContinue |
            Where-Object {
                $_.ProcessName -like 'ChatGPT*' -or
                $_.ProcessName -eq 'codex' -or
                $_.ProcessName -like 'codex-code-mode-host*' -or
                $_.ProcessName -like 'codex-command-runner*'
            }
    )

    if ($blocking.Count -gt 0) {
        $names = ($blocking | Select-Object -ExpandProperty ProcessName -Unique) -join ', '
        throw "Codex/ChatGPT is still running ($names). Fully exit it, then run this script from a separate PowerShell window."
    }
}

function Get-BackupRelativeItems {
    param([string]$HomePath)

    $items = New-Object System.Collections.Generic.List[string]
    foreach ($name in @(
        'sessions',
        'archived_sessions',
        'history-sync-backups',
        'session_index.jsonl',
        'sqlite',
        'generated_images',
        'visualizations'
    )) {
        if (Test-Path -LiteralPath (Join-Path $HomePath $name)) {
            $items.Add($name)
        }
    }

    foreach ($pattern in @('state_*.sqlite*', '.codex-global-state.json*')) {
        Get-ChildItem -LiteralPath $HomePath -File -Filter $pattern -ErrorAction SilentlyContinue |
            ForEach-Object {
                if (-not $items.Contains($_.Name)) {
                    $items.Add($_.Name)
                }
            }
    }

    return @($items | Sort-Object -Unique)
}

function Copy-RelativeItem {
    param(
        [string]$SourceRoot,
        [string]$RelativePath,
        [string]$TargetRoot
    )

    $sourcePath = Join-Path $SourceRoot $RelativePath
    $targetPath = Join-Path $TargetRoot $RelativePath
    $targetParent = Split-Path -Parent $targetPath

    New-Item -ItemType Directory -Path $targetParent -Force | Out-Null
    Copy-Item -LiteralPath $sourcePath -Destination $targetPath -Recurse -Force
}

function Write-Checksums {
    param(
        [string]$PayloadRoot,
        [string]$OutputPath
    )

    $resolvedPayload = (Resolve-Path -LiteralPath $PayloadRoot).Path
    $files = @(
        Get-ChildItem -LiteralPath $resolvedPayload -Recurse -File |
            Sort-Object FullName |
            ForEach-Object {
                [PSCustomObject]@{
                    Path = $_.FullName.Substring($resolvedPayload.Length + 1)
                    Length = $_.Length
                    SHA256 = (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash
                }
            }
    )

    [PSCustomObject]@{ Files = $files } |
        ConvertTo-Json -Depth 4 |
        Set-Content -LiteralPath $OutputPath -Encoding UTF8
}

function Test-Checksums {
    param(
        [string]$PayloadRoot,
        [string]$ChecksumsPath
    )

    $checksums = Get-Content -LiteralPath $ChecksumsPath -Raw | ConvertFrom-Json
    foreach ($entry in @($checksums.Files)) {
        $filePath = Join-Path $PayloadRoot $entry.Path
        if (-not (Test-Path -LiteralPath $filePath -PathType Leaf)) {
            throw "Backup verification failed: missing file $($entry.Path)"
        }

        $file = Get-Item -LiteralPath $filePath
        if ($file.Length -ne [long]$entry.Length) {
            throw "Backup verification failed: size mismatch for $($entry.Path)"
        }

        $actualHash = (Get-FileHash -LiteralPath $filePath -Algorithm SHA256).Hash
        if ($actualHash -ne $entry.SHA256) {
            throw "Backup verification failed: SHA-256 mismatch for $($entry.Path)"
        }
    }
}

function Invoke-Backup {
    param(
        [string]$HomePath,
        [string]$RootPath
    )

    Assert-CodexStopped

    if (-not (Test-Path -LiteralPath $HomePath -PathType Container)) {
        throw "Codex home was not found: $HomePath"
    }

    $root = [System.IO.Path]::GetFullPath($RootPath)
    $homeWithSlash = $HomePath.TrimEnd('\') + '\'
    if (($root.TrimEnd('\') + '\').StartsWith($homeWithSlash, [System.StringComparison]::OrdinalIgnoreCase)) {
        throw 'DestinationRoot must not be inside CODEX_HOME.'
    }

    New-Item -ItemType Directory -Path $root -Force | Out-Null

    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $backupName = "codex-chat-backup-$stamp"
    $backupDirectory = Join-Path $root $backupName
    $payload = Join-Path $backupDirectory 'payload'
    $zipPath = "$backupDirectory.zip"

    if ((Test-Path -LiteralPath $backupDirectory) -or (Test-Path -LiteralPath $zipPath)) {
        throw "Backup destination already exists: $backupDirectory"
    }

    New-Item -ItemType Directory -Path $payload -Force | Out-Null
    $included = @(Get-BackupRelativeItems -HomePath $HomePath)
    foreach ($relativePath in $included) {
        Copy-RelativeItem -SourceRoot $HomePath -RelativePath $relativePath -TargetRoot $payload
    }

    $appPackages = @(
        Get-AppxPackage -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -match '(Codex|ChatGPT)' } |
            Select-Object Name, Version
    )

    $manifest = [PSCustomObject]@{
        Format = 'codex-chat-backup-v1'
        CreatedAtUtc = (Get-Date).ToUniversalTime().ToString('o')
        SourceCodexHome = $HomePath
        AppPackages = $appPackages
        Included = $included
        ExcludedSecrets = @(
            'auth.json',
            '.sandbox-secrets',
            'cap_sid',
            'installation_id',
            'browser profile and connector credentials'
        )
        Notes = @(
            'This package contains local conversation content and may be sensitive.',
            'Repository files and other files referenced by conversations are not included.',
            'Raw local-state restore is a best-effort migration method and is not a documented import API.'
        )
    }

    $manifest |
        ConvertTo-Json -Depth 6 |
        Set-Content -LiteralPath (Join-Path $backupDirectory 'manifest.json') -Encoding UTF8

    Write-Checksums -PayloadRoot $payload -OutputPath (Join-Path $backupDirectory 'checksums.json')
    Copy-Item -LiteralPath $PSCommandPath -Destination (Join-Path $backupDirectory 'codex-chat-migration.ps1') -Force
    foreach ($launcherName in @('备份.cmd', '恢复.cmd')) {
        $launcherPath = Join-Path (Split-Path -Parent $PSCommandPath) $launcherName
        if (Test-Path -LiteralPath $launcherPath -PathType Leaf) {
            Copy-Item -LiteralPath $launcherPath -Destination (Join-Path $backupDirectory $launcherName) -Force
        }
    }

    Compress-Archive -Path (Join-Path $backupDirectory '*') -DestinationPath $zipPath -CompressionLevel Optimal

    $sessionCount = @(
        Get-ChildItem -LiteralPath (Join-Path $payload 'sessions') -Recurse -File -Filter '*.jsonl' -ErrorAction SilentlyContinue
    ).Count
    $archivedCount = @(
        Get-ChildItem -LiteralPath (Join-Path $payload 'archived_sessions') -Recurse -File -Filter '*.jsonl' -ErrorAction SilentlyContinue
    ).Count

    Write-Host "Backup complete."
    Write-Host "ZIP: $zipPath"
    Write-Host "Active sessions: $sessionCount"
    Write-Host "Archived sessions: $archivedCount"
    Write-Host 'Keep the ZIP encrypted or on trusted storage; it contains conversation text.'
}

function Resolve-BackupRoot {
    param(
        [string]$SourcePath,
        [ref]$TemporaryDirectory
    )

    $resolved = (Resolve-Path -LiteralPath $SourcePath).Path
    if (Test-Path -LiteralPath $resolved -PathType Container) {
        return $resolved
    }

    if ([System.IO.Path]::GetExtension($resolved) -ne '.zip') {
        throw 'Restore source must be a backup directory or .zip file.'
    }

    $temp = Join-Path ([System.IO.Path]::GetTempPath()) ("codex-chat-restore-" + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $temp -Force | Out-Null
    Expand-Archive -LiteralPath $resolved -DestinationPath $temp -Force
    $TemporaryDirectory.Value = $temp

    if (Test-Path -LiteralPath (Join-Path $temp 'manifest.json')) {
        return $temp
    }

    $manifest = Get-ChildItem -LiteralPath $temp -Recurse -File -Filter 'manifest.json' | Select-Object -First 1
    if ($null -eq $manifest) {
        throw 'manifest.json was not found in the backup.'
    }

    return $manifest.Directory.FullName
}

function Invoke-Restore {
    param(
        [string]$HomePath,
        [string]$SourcePath,
        [switch]$AllowExistingSessions,
        [switch]$DoNotSavePreviousState,
        [string]$PreviousStateParent
    )

    Assert-CodexStopped

    if ([string]::IsNullOrWhiteSpace($SourcePath)) {
        throw 'Restore mode requires -Source <backup-directory-or-zip>.'
    }

    $temporaryDirectory = $null
    try {
        $backupRoot = Resolve-BackupRoot -SourcePath $SourcePath -TemporaryDirectory ([ref]$temporaryDirectory)
        $manifestPath = Join-Path $backupRoot 'manifest.json'
        $checksumsPath = Join-Path $backupRoot 'checksums.json'
        $payload = Join-Path $backupRoot 'payload'

        foreach ($requiredPath in @($manifestPath, $checksumsPath, $payload)) {
            if (-not (Test-Path -LiteralPath $requiredPath)) {
                throw "Invalid backup: missing $requiredPath"
            }
        }

        $manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
        if ($manifest.Format -ne 'codex-chat-backup-v1') {
            throw "Unsupported backup format: $($manifest.Format)"
        }

        Test-Checksums -PayloadRoot $payload -ChecksumsPath $checksumsPath

        $existingSessionsPath = Join-Path $HomePath 'sessions'
        $existingSessionCount = @(
            Get-ChildItem -LiteralPath $existingSessionsPath -Recurse -File -Filter '*.jsonl' -ErrorAction SilentlyContinue
        ).Count
        if ($existingSessionCount -gt 0 -and -not $AllowExistingSessions) {
            throw "The target already has $existingSessionCount local session(s). Restore to a fresh installation, or rerun with -Force after reviewing the overwrite risk."
        }

        New-Item -ItemType Directory -Path $HomePath -Force | Out-Null

        $payloadItems = @(Get-ChildItem -LiteralPath $payload -Force)
        $existingTargets = @(
            $payloadItems |
                Where-Object { Test-Path -LiteralPath (Join-Path $HomePath $_.Name) }
        )

        $rollbackRoot = $null
        if ($existingTargets.Count -gt 0 -and -not $DoNotSavePreviousState) {
            $rollbackParentPath = if ([string]::IsNullOrWhiteSpace($PreviousStateParent)) {
                Split-Path -Parent $HomePath
            }
            else {
                [System.IO.Path]::GetFullPath($PreviousStateParent)
            }
            New-Item -ItemType Directory -Path $rollbackParentPath -Force | Out-Null
            $rollbackRoot = Join-Path $rollbackParentPath ('.codex.pre-restore-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
            New-Item -ItemType Directory -Path $rollbackRoot -Force | Out-Null
            foreach ($item in $existingTargets) {
                Copy-Item -LiteralPath (Join-Path $HomePath $item.Name) -Destination (Join-Path $rollbackRoot $item.Name) -Recurse -Force
            }
        }

        foreach ($item in $payloadItems) {
            $target = Join-Path $HomePath $item.Name
            if ($item.PSIsContainer -and (Test-Path -LiteralPath $target -PathType Container)) {
                Get-ChildItem -LiteralPath $item.FullName -Force |
                    ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination $target -Recurse -Force }
            }
            else {
                Copy-Item -LiteralPath $item.FullName -Destination $target -Recurse -Force
            }
        }

        Write-Host 'Restore complete.'
        if ($null -ne $rollbackRoot) {
            Write-Host "Previous target state: $rollbackRoot"
        }
        Write-Host 'Start ChatGPT/Codex and sign in with the same account. Do not copy auth.json from the old computer.'
    }
    finally {
        if ($null -ne $temporaryDirectory -and (Test-Path -LiteralPath $temporaryDirectory)) {
            Remove-Item -LiteralPath $temporaryDirectory -Recurse -Force
        }
    }
}

$resolvedCodexHome = Get-CodexHome -RequestedPath $CodexHome

if ($Mode -eq 'Backup') {
    Invoke-Backup -HomePath $resolvedCodexHome -RootPath $DestinationRoot
}
else {
    if ($SkipRollback -and -not [string]::IsNullOrWhiteSpace($RollbackParent)) {
        throw '-SkipRollback and -RollbackParent cannot be used together.'
    }
    Invoke-Restore -HomePath $resolvedCodexHome -SourcePath $Source -AllowExistingSessions:$Force -DoNotSavePreviousState:$SkipRollback -PreviousStateParent $RollbackParent
}
