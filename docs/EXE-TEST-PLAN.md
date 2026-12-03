# План изолированного теста Buildbook-Setup.exe

Тест выполняется только в Windows Sandbox/VM, не на рабочем профиле.

1. Создать профиль:

```powershell
$profile = powershell -ExecutionPolicy Bypass -File tests/prepare-installer-isolated-profile.ps1 | ConvertFrom-Json
```

2. Запустить `dist/installer/Buildbook-Setup.exe` в чистой VM. Зафиксировать скриншоты приветствия, выбора папки, прогресса, ошибки и завершения.
3. Пройти мастер с клавиатурой: `Tab` по полям, `Alt+О`/кнопка обзора, `Enter` на «Продолжить», `Escape` на «Отмена». Проверить масштаб Windows 100% и 150%.
4. Для чистой установки выбрать `$profile.Clean`, включить запуск после установки и проверить отсутствие консоли/BAT.
5. Для обновления скопировать установленный профиль в `$profile.Installed`, добавить пользовательские файлы в `data` и `.env`, затем запустить EXE в режиме обновления. Проверить сохранность данных и Telegram-настроек.
6. Прервать процесс после создания `update-state.json`, снова запустить обновление и проверить восстановление из backup.
7. Вызвать ошибку запуска в отдельной копии и проверить rollback в `$profile.Rollback`.
8. Сохранить `%LOCALAPPDATA%\Buildbook\logs\install.log`, `update.log`, `buildbook-install.json` и SHA-256 EXE.

Ожидаемый результат: код 0, health API Buildbook, сохранённые данные, отсутствие BAT и видимой PowerShell-консоли. До появления изолированной VM этот план подготовлен, но UI-прогон не считается выполненным.
