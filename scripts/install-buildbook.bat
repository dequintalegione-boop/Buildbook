@echo off
chcp 65001 >nul
setlocal
title Buildbook - установка
set "SCRIPT_DIR=%~dp0"
set "SCRIPT_PATH=%SCRIPT_DIR%install-buildbook.ps1"
if not exist "%SCRIPT_PATH%" (
  echo Файл мастера не найден рядом с BAT. Скачиваю актуальную версию...
  powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "$u='https://raw.githubusercontent.com/dequintalegione-boop/Buildbook/main/scripts/install-buildbook.ps1'; Invoke-WebRequest -Uri $u -OutFile $env:TEMP\buildbook-install-buildbook.ps1"
  if errorlevel 1 (
    echo Не удалось скачать мастер установки.
    pause
    exit /b 1
  )
  set "SCRIPT_PATH=%TEMP%\buildbook-install-buildbook.ps1"
)
echo.
echo Buildbook: запуск мастера установки...
echo Не закрывайте это окно до завершения мастера.
echo.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_PATH%"
if errorlevel 1 (
  echo.
  echo Установка завершилась с ошибкой. Скопируйте сообщение выше для диагностики.
  pause
  exit /b 1
)
echo.
echo Установка Buildbook завершена.
pause
endlocal
