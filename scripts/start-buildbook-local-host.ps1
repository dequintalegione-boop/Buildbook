$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$logDir = Join-Path $root 'data'
$logFile = Join-Path $logDir 'local-host.log'
New-Item -ItemType Directory -Path $logDir -Force | Out-Null
function Write-HostLog([string]$message, [string]$level = 'INFO') {
  $line = ('[{0}] {1} {2}' -f (Get-Date).ToString('s'), $level, $message)
  Add-Content -LiteralPath $logFile -Value $line -Encoding UTF8
  Write-Host $line
}
try {
Set-Location $root
Write-HostLog 'Запуск локального хоста.'

$nodeCommand = Get-Command node.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
if ($nodeCommand) { $nodePath = $nodeCommand.Source }
else {
  foreach ($base in @($env:ProgramFiles, ${env:ProgramFiles(x86)}, (Join-Path $env:LOCALAPPDATA 'Programs'))) {
    if (-not $base) { continue }
    $candidate = Join-Path $base 'nodejs\node.exe'
    if (Test-Path -LiteralPath $candidate -PathType Leaf) { $nodePath = $candidate; break }
  }
}
if (-not $nodePath) {
  throw 'Node.js 22 LTS или новее не найден. Установите Node.js 22 LTS и перезапустите Buildbook.'
}

$nodeVersion = & $nodePath -p "process.versions.node"
$nodeExitCode = $LASTEXITCODE
if ($nodeExitCode -ne 0 -or $nodeVersion -notmatch '^v?(\d+)\.') {
  throw 'Не удалось определить версию Node.js. Проверьте установку Node.js и PATH.'
}
if ([int]$Matches[1] -lt 22) {
  throw "Для локального хоста требуется Node.js 22 LTS или новее. Обнаружена версия $nodeVersion."
}

$envFile = Join-Path $root '.env'
$dataDir = Join-Path $env:LOCALAPPDATA 'Buildbook\data'
if (-not (Test-Path $envFile)) {
  Copy-Item (Join-Path $root '.env.example') $envFile
  New-Item -ItemType Directory -Path $dataDir -Force | Out-Null
  $content = Get-Content -LiteralPath $envFile -Raw
  $content = $content -replace 'BUILDBOOK_PROFILE_PATH=.*', ("BUILDBOOK_PROFILE_PATH=" + (Join-Path $dataDir 'profile.json'))
  $content = $content -replace 'BUILDBOOK_PROFILE_LOCK_PATH=.*', ("BUILDBOOK_PROFILE_LOCK_PATH=" + (Join-Path $dataDir 'profile.lock'))
  $content = $content -replace 'BUILDBOOK_TELEGRAM_INBOX_PATH=.*', ("BUILDBOOK_TELEGRAM_INBOX_PATH=" + (Join-Path $dataDir 'telegram-inbox.json'))
  $content = $content -replace 'BUILDBOOK_TELEGRAM_OFFSET_PATH=.*', ("BUILDBOOK_TELEGRAM_OFFSET_PATH=" + (Join-Path $dataDir 'telegram-offset.json'))
  $content = $content -replace 'BUILDBOOK_TELEGRAM_INSTANCE_LOCK_PATH=.*', ("BUILDBOOK_TELEGRAM_INSTANCE_LOCK_PATH=" + (Join-Path $dataDir 'telegram.lock'))
  Set-Content -LiteralPath $envFile -Value $content -Encoding utf8 -NoNewline
  Write-Host 'Создан локальный .env и настроена папка данных:' $dataDir
}

# A copied .env.example contains a public placeholder. Never use it as the
# local API secret: generate a fresh random key even when .env already exists.
$existingEnv = Get-Content -LiteralPath $envFile -Raw
$tokenMatch = [regex]::Match($existingEnv, '(?m)^BUILDBOOK_LOCAL_API_TOKEN=(.*)$')
$existingToken = if ($tokenMatch.Success) { $tokenMatch.Groups[1].Value.Trim() } else { '' }
if ($existingToken -match '^REPLACE_' -or $existingToken.Length -lt 32 -or $existingToken.Length -gt 4096) {
  $generatedToken = & $nodePath -e "process.stdout.write(require('node:crypto').randomBytes(32).toString('hex'))"
  if (-not $generatedToken -or $generatedToken.Length -lt 32) {
    throw 'Не удалось автоматически создать секрет локального API.'
  }
  if ($tokenMatch.Success) {
    $existingEnv = [regex]::Replace($existingEnv, '(?m)^BUILDBOOK_LOCAL_API_TOKEN=.*$', ("BUILDBOOK_LOCAL_API_TOKEN=" + $generatedToken))
  } else {
    $existingEnv = $existingEnv.TrimEnd() + [Environment]::NewLine + ("BUILDBOOK_LOCAL_API_TOKEN=" + $generatedToken) + [Environment]::NewLine
  }
  Set-Content -LiteralPath $envFile -Value $existingEnv -Encoding utf8 -NoNewline
  Write-Host 'Секрет локального API автоматически создан. Копировать его в приложение не нужно.'
}

# Keep the host API secret readable only by the current Windows account.
$identity = (& whoami.exe).Trim()
if (-not $identity -or $identity -match '[\r\n]') {
  throw 'Не удалось определить текущую учётную запись Windows для защиты файла .env.'
}
& icacls.exe $envFile '/reset' | Out-Null
if ($LASTEXITCODE -ne 0) {
  throw 'Не удалось сбросить ACL файла .env перед защитой секрета.'
}
& icacls.exe $envFile '/inheritancelevel:r' | Out-Null
if ($LASTEXITCODE -ne 0) {
  throw 'Не удалось отключить наследование прав для .env.'
}
& icacls.exe $envFile '/grant:r' ($identity + ':(F)') | Out-Null
if ($LASTEXITCODE -ne 0) {
  throw 'Не удалось ограничить доступ к .env. Локальный хост не будет запущен с небезопасными правами на секреты.'
}

Write-Host 'При открытии Buildbook через локальный хост подключение PWA выполняется автоматически.'
Write-Host 'Токен Telegram и ваш user ID позже вводятся в мастере внутри приложения.'
Write-Host 'Запускаю локальный хост...'

if ((Test-Path $logFile) -and (Get-Item $logFile).Length -gt 5MB) {
  $previousLog = "$logFile.1"
  if (Test-Path $previousLog) { Remove-Item $previousLog -Force }
  Move-Item $logFile $previousLog -Force
}

[Console]::OutputEncoding = New-Object Text.UTF8Encoding($false)
# In Windows PowerShell, Tee-Object appends UTF-16 to the UTF-8 launcher log.
$ErrorActionPreference = 'Continue'
& $nodePath --env-file="$envFile" (Join-Path $root 'host\run-buildbook-local-host.mjs') 2>&1 |
  ForEach-Object {
    Add-Content -LiteralPath $logFile -Value ([string]$_) -Encoding UTF8 -ErrorAction Stop
    Write-Host ([string]$_)
  }
$exitCode = $LASTEXITCODE
exit $exitCode
} catch {
  $message = $_.Exception.Message
  try { Write-HostLog $message 'ERROR' } catch { Write-Error $message }
  exit 1
}
