# Buildbook-Setup.exe

Основной пользовательский установщик — `Buildbook-Setup.exe`. Он не запускает BAT-файлы и не требует скриптов рядом: PowerShell-ресурсы мастера встроены внутрь single-file EXE и временно извлекаются только на время работы.

## Сборка

Требуется .NET SDK 8+ и Windows SDK:

```powershell
powershell -ExecutionPolicy Bypass -File scripts/build-installer-exe.ps1
```

Результат: `dist/installer/Buildbook-Setup.exe`, `Buildbook-Setup.exe.sha256` и `build-info.json`. Сборка self-contained для `win-x64` и не требует .NET Runtime на компьютере пользователя.

## Подписанный пакет обновления

Подпись пакета не заменяется commit SHA. Для релиза создаётся RSA-ключ вне репозитория, а приватный ключ не публикуется:

```powershell
node scripts/create-release-manifest.mjs --root <prepared-package> --private-key <private-key.pem> --commit <40-char-sha>
```

В пакет добавляются `release-manifest.json`, `release-manifest.sig` и `release-public-key.pem`. Updater проверяет RSA-SHA256-подпись и SHA-256 каждого файла до остановки хоста и замены установки.

## Проверка EXE

После сборки проверяется SHA-256 из `.sha256`, наличие встроенных ресурсов и запуск мастера в отдельной тестовой папке. Рабочий профиль не используется.
