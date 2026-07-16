@echo off
setlocal EnableExtensions

for %%I in ("%~dp0.") do set "BASE=%%~fI"
set "SCRIPT=%BASE%\codex-chat-migration.ps1"

if not exist "%SCRIPT%" (
    echo [ERROR] File not found: %SCRIPT%
    echo Keep this CMD file and codex-chat-migration.ps1 in the same folder.
    echo.
    pause
    exit /b 1
)

echo Codex local chat backup
echo Backup folder: %BASE%
echo.
echo Fully exit ChatGPT/Codex, including its system-tray process, before continuing.
echo.

powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%" -Mode Backup -DestinationRoot "%BASE%"
set "RESULT=%ERRORLEVEL%"

echo.
if "%RESULT%"=="0" (
    echo Backup complete. The ZIP is in the same folder as this CMD file.
) else (
    echo Backup did not complete. Review the error above and try again.
)
echo.
pause
exit /b %RESULT%
