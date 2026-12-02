@echo off
chcp 65001 >nul
setlocal
title Buildbook installer
set "SCRIPT_DIR=%~dp0"
set "SCRIPT_PATH=%SCRIPT_DIR%install-buildbook.ps1"

if exist "%SCRIPT_PATH%" goto run_installer

echo PowerShell installer was not found next to this BAT file.
echo Downloading the latest installer from GitHub...
set "TEMP_SCRIPT=%TEMP%\buildbook-install-buildbook.ps1"
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "Invoke-WebRequest -Uri 'https://raw.githubusercontent.com/dequintalegione-boop/Buildbook/main/scripts/install-buildbook.ps1' -OutFile '%TEMP_SCRIPT%'"
if errorlevel 1 goto download_failed
set "SCRIPT_PATH=%TEMP_SCRIPT%"

:run_installer
echo.
echo Starting Buildbook setup wizard...
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_PATH%"
if errorlevel 1 goto install_failed
echo.
echo Buildbook installation completed.
pause
endlocal
exit /b 0

:download_failed
echo.
echo Could not download the PowerShell installer.
pause
endlocal
exit /b 1

:install_failed
echo.
echo Buildbook installation failed. Copy the PowerShell error above.
pause
endlocal
exit /b 1
