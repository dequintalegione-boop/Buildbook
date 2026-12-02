@echo off
setlocal
title Buildbook - установка
set "SCRIPT_DIR=%~dp0"
echo.
echo Buildbook: запуск мастера установки...
echo Не закрывайте это окно до завершения мастера.
echo.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%install-buildbook.ps1"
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
