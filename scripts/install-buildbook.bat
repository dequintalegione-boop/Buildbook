@echo off
setlocal EnableExtensions
chcp 65001 >nul
set "SCRIPT=%~dp0install-buildbook.ps1"
if not exist "%SCRIPT%" exit /b 1
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%" %*
set "CODE=%ERRORLEVEL%"
if not "%CODE%"=="0" echo Buildbook installer failed. Exit code: %CODE%
exit /b %CODE%
