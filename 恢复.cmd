@echo off
setlocal EnableExtensions EnableDelayedExpansion

for %%I in ("%~dp0.") do set "BASE=%%~fI"
set "SCRIPT=%BASE%\codex-chat-migration.ps1"

if not exist "%SCRIPT%" (
    echo [ERROR] File not found: %SCRIPT%
    echo Keep this CMD file and codex-chat-migration.ps1 in the same folder.
    echo.
    pause
    exit /b 1
)

echo Codex local chat restore
echo.
echo Fully exit ChatGPT/Codex, including its system-tray process, before continuing.
echo.

set "BACKUP_SOURCE="
set /a COUNT=0
for /f "delims=" %%F in ('dir /b /a-d /o-d "%BASE%\codex-chat-backup-*.zip" 2^>nul') do (
    set /a COUNT+=1
    set "ZIP_!COUNT!=%%F"
)

if !COUNT! gtr 0 goto choose_zip

if exist "%BASE%\manifest.json" if exist "%BASE%\payload\" (
    set "BACKUP_SOURCE=%BASE%"
    echo This is an extracted backup folder. It will be used directly.
    goto backup_selected
)

echo [ERROR] No codex-chat-backup-*.zip file was found here.
echo Keep this CMD file, codex-chat-migration.ps1, and the backup ZIP in the same folder.
echo.
pause
exit /b 1

:choose_zip
echo Available backups, newest first:
for /l %%N in (1,1,!COUNT!) do echo   %%N. !ZIP_%%N!
echo.
set "SELECT=1"
set /p "SELECT=Enter a backup number, or press Enter for 1: "

for /l %%N in (1,1,!COUNT!) do (
    if "!SELECT!"=="%%N" set "BACKUP_SOURCE=%BASE%\!ZIP_%%N!"
)

if not defined BACKUP_SOURCE (
    echo [ERROR] Invalid selection.
    echo.
    pause
    exit /b 1
)

:backup_selected
echo.
echo Selected backup: !BACKUP_SOURCE!
echo.
echo If the destination computer already has local sessions:
echo   N = Stop without overwriting existing sessions. Recommended.
echo   Y = Force restore. Existing target state is saved first.
echo.
choice /C NY /N /M "Choose [N/Y]: "
if errorlevel 2 (
    set "FORCE_ARG=-Force"
) else (
    set "FORCE_ARG="
)

echo.
echo Save the destination computer's current Codex state before restoring?
echo   Y = Save it first. Recommended.
echo   N = Do not save it. Overwritten state cannot be recovered by this script.
echo.
choice /C YN /N /M "Choose [Y/N]: "
if errorlevel 2 (
    set "ROLLBACK_ARG=-SkipRollback"
) else (
    echo.
    echo Where should the previous state be saved?
    echo   1. User profile folder. Default.
    echo   2. Same folder as this CMD file.
    echo   3. A custom folder.
    echo.
    set "ROLLBACK_CHOICE=1"
    set /p "ROLLBACK_CHOICE=Enter 1, 2, or 3; press Enter for 1: "

    if "!ROLLBACK_CHOICE!"=="1" set "ROLLBACK_ARG="
    if "!ROLLBACK_CHOICE!"=="2" set "ROLLBACK_ARG=-RollbackParent "!BASE!""
    if "!ROLLBACK_CHOICE!"=="3" (
        set "CUSTOM_ROLLBACK="
        set /p "CUSTOM_ROLLBACK=Enter the parent folder path: "
        if not defined CUSTOM_ROLLBACK (
            echo [ERROR] The custom folder path cannot be empty.
            echo.
            pause
            exit /b 1
        )
        set "ROLLBACK_ARG=-RollbackParent "!CUSTOM_ROLLBACK!""
    )

    if not defined ROLLBACK_ARG if not "!ROLLBACK_CHOICE!"=="1" (
        echo [ERROR] Invalid save-location selection.
        echo.
        pause
        exit /b 1
    )
)

echo.
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%" -Mode Restore -Source "!BACKUP_SOURCE!" !FORCE_ARG! !ROLLBACK_ARG!
set "RESULT=!ERRORLEVEL!"

echo.
if "!RESULT!"=="0" (
    echo Restore complete. Start ChatGPT/Codex and sign in again.
) else (
    echo Restore did not complete. Review the error above and try again.
)
echo.
pause
exit /b !RESULT!
