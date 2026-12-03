param([ValidateSet('auto','install','update','repair','uninstall')][string]$Mode='auto',[string]$InstallRoot='', [switch]$NoLaunch,[switch]$KeepTemp)
$ErrorActionPreference='Stop'; Set-StrictMode -Version Latest
[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
$Code=@{Ok=0;General=1;Host=2;Download=3;Dependencies=4;Cancelled=5;Locked=6;Rollback=7;Package=8;Disk=9;Restore=10}
$settingsDir=Join-Path $env:LOCALAPPDATA 'Buildbook'; $settingsPath=Join-Path $settingsDir 'install-path.json'; $logDir=Join-Path $settingsDir 'logs'; $logPath=Join-Path $logDir 'install.log'; $lockPath=Join-Path $settingsDir 'installer.lock'; $tempRoot=Join-Path $env:TEMP ('Buildbook-installer-'+[guid]::NewGuid().ToString('N')); $repo='dequintalegione-boop/Buildbook'; $releaseTag='v2.35.4'; $port=43127; $lockStream=$null; $backupRoot=$null; $changed=$false
 $progressPath=Join-Path $settingsDir 'install-progress.json'
function Set-Progress([int]$p,[string]$s){try{AtomicWrite $progressPath (@{progress=$p;stage=$s;updatedAt=[DateTime]::UtcNow.ToString('o')}|ConvertTo-Json)}catch{} }
function Log([string]$m,[string]$l='INFO'){try{New-Item $logDir -ItemType Directory -Force|Out-Null;Add-Content $logPath ('[{0}] {1} {2}' -f (Get-Date).ToString('s'),$l,$m) -Encoding UTF8}catch{}}
function Fail([int]$c,[string]$m){Log $m 'ERROR';try{Add-Type -AssemblyName System.Windows.Forms;[Windows.Forms.MessageBox]::Show($m,'Buildbook — установщик',[Windows.Forms.MessageBoxButtons]::OK,[Windows.Forms.MessageBoxIcon]::Error)|Out-Null}catch{Write-Error $m};exit $c}
function AtomicWrite([string]$p,[string]$t){$q=$p+'.'+[guid]::NewGuid().ToString('N')+'.tmp';try{[IO.File]::WriteAllText($q,$t,(New-Object Text.UTF8Encoding($false)));Move-Item $q $p -Force}finally{if(Test-Path $q){Remove-Item $q -Force -ErrorAction SilentlyContinue}}}
function Get-InstallRoot{if($InstallRoot){return [IO.Path]::GetFullPath($InstallRoot)};if(Test-Path $settingsPath){try{$v=Get-Content $settingsPath -Raw -Encoding UTF8|ConvertFrom-Json;if($v.installPath -and(Test-Path $v.installPath -PathType Container)){return [IO.Path]::GetFullPath([string]$v.installPath)}}catch{Log 'Сохранённый путь повреждён.' 'WARN'}};Add-Type -AssemblyName System.Windows.Forms;$d=New-Object Windows.Forms.FolderBrowserDialog;$d.Description='Выберите родительскую папку. Внутри будет создана папка Buildbook.';$d.ShowNewFolderButton=$true;$default=Join-Path $env:LOCALAPPDATA 'Programs';New-Item $default -ItemType Directory -Force|Out-Null;$d.SelectedPath=$default;if($d.ShowDialog() -ne [Windows.Forms.DialogResult]::OK){Fail $Code.Cancelled 'Установка отменена пользователем.'};$p=[IO.Path]::GetFullPath($d.SelectedPath);if([IO.Path]::GetFileName($p.TrimEnd([char]92)) -ieq 'Buildbook'){return $p};Join-Path $p 'Buildbook'}
function Test-InstallPath([string]$p){$p=[IO.Path]::GetFullPath($p).TrimEnd([char]92);if($p -eq [IO.Path]::GetPathRoot($p).TrimEnd([char]92)){Fail $Code.General 'Нельзя устанавливать Buildbook в корень диска.'};if($p -match '(?i)\\(Windows|Program Files|Program Files \(x86\))(\\|$)'){Fail $Code.General 'Выберите пользовательскую папку, а не системный каталог.'};$parent=Split-Path $p -Parent;New-Item $parent -ItemType Directory -Force|Out-Null;try{$q=Join-Path $parent ('.buildbook-write-'+[guid]::NewGuid());[IO.File]::WriteAllText($q,'test');Remove-Item $q -Force}catch{Fail $Code.General 'Нет прав на запись в выбранную папку.'};$drive=Get-PSDrive -Name ([IO.Path]::GetPathRoot($p).Substring(0,1)) -ErrorAction SilentlyContinue;if($drive -and $drive.Free -lt 500MB){Fail $Code.Disk 'На выбранном диске недостаточно свободного места.'}}
function Test-NodeBase{$n=Get-Command node.exe -CommandType Application -ErrorAction SilentlyContinue|Select-Object -First 1;if(-not $n){foreach($p in @((Join-Path $env:ProgramFiles 'nodejs\node.exe'),(Join-Path $env:LOCALAPPDATA 'Programs\nodejs\node.exe'))){if(Test-Path $p){$env:Path=(Split-Path $p)+';'+$env:Path;$n=Get-Command node.exe -ErrorAction SilentlyContinue|Select-Object -First 1;break}}};if(-not $n){return $false};try{$v=&$n.Source -p 'process.versions.node';return($LASTEXITCODE -eq 0 -and $v -match '^(\d+)\.' -and [int]$Matches[1] -ge 22)}catch{return $false}}
function Ensure-Node{if(Test-NodeBase){return $true};try{Add-Type -AssemblyName System.Windows.Forms;$ask=[Windows.Forms.MessageBox]::Show('Для Buildbook требуется Node.js 22 LTS или новее. Установить официальный компонент автоматически через winget?','Buildbook — компонент',[Windows.Forms.MessageBoxButtons]::YesNo,[Windows.Forms.MessageBoxIcon]::Question);if($ask -ne [Windows.Forms.DialogResult]::Yes){return $false};$winget=Get-Command winget.exe -ErrorAction SilentlyContinue|Select-Object -First 1;if(-not $winget){return $false};&$winget.Source install --id OpenJS.NodeJS.LTS --exact --source winget --silent --accept-package-agreements --accept-source-agreements|Out-Null;$env:Path=([Environment]::GetEnvironmentVariable('Path','Machine')+';'+[Environment]::GetEnvironmentVariable('Path','User')+';'+$env:Path);Start-Sleep 2;return(Test-NodeBase)}catch{Log ('Автоматическая установка Node.js: '+$_.Exception.Message) 'WARN';return $false}}
function Test-Node{if(Test-NodeBase){return $true};return Ensure-Node}
function Download([string]$u,[string]$o){for($i=1;$i -le 3;$i++){try{Invoke-WebRequest $u -OutFile $o -UseBasicParsing -TimeoutSec 180 -Headers @{'User-Agent'='Buildbook-Installer'};if((Get-Item $o).Length -gt 1024){return};throw 'Пустой ответ'}catch{Log ('Скачивание, попытка '+$i+': '+$_.Exception.Message) 'WARN';if($i -lt 3){Start-Sleep (2*$i)}}};Fail $Code.Download 'Не удалось скачать актуальную версию Buildbook.'}
function Get-Package([string]$r){New-Item $r -ItemType Directory -Force|Out-Null;$z=Join-Path $r 'Buildbook-signed.zip';Download ('https://github.com/'+$repo+'/releases/download/'+$releaseTag+'/Buildbook-signed.zip') $z;try{Expand-Archive -LiteralPath $z -DestinationPath $r}catch{Fail $Code.Package 'Подписанный архив Buildbook повреждён.'};$d=Get-ChildItem $r -Directory|Where-Object Name -like 'Buildbook-*'|Select-Object -First 1;if(-not $d -or -not(Test-Path (Join-Path $d.FullName 'index.html')) -or -not(Test-Path (Join-Path $d.FullName 'host\run-buildbook-local-host.mjs'))){Fail $Code.Package 'В подписанном архиве отсутствуют обязательные файлы.'};$verifier=Join-Path $PSScriptRoot 'verify-buildbook-package.mjs';foreach($required in @('release-manifest.json','release-manifest.sig','release-public-key.pem')){if(-not(Test-Path (Join-Path $d.FullName $required) -PathType Leaf)){Fail $Code.Package ('В пакете отсутствует файл подписи: '+$required)}};$manifest=Get-Content -LiteralPath (Join-Path $d.FullName 'release-manifest.json') -Raw -Encoding UTF8|ConvertFrom-Json;$sha=[string]$manifest.commit;if($sha -notmatch '^[a-fA-F0-9]{40}$'){Fail $Code.Package 'Подписанный манифест содержит некорректную версию.'};$node=Get-Command node.exe -CommandType Application -ErrorAction SilentlyContinue|Select-Object -First 1;if(-not $node){Fail $Code.Dependencies 'Для проверки подписи нужен Node.js.'};& $node.Source $verifier --root $d.FullName --manifest (Join-Path $d.FullName 'release-manifest.json') --signature (Join-Path $d.FullName 'release-manifest.sig') --public-key (Join-Path $d.FullName 'release-public-key.pem')|Out-Null;if($LASTEXITCODE -ne 0){Fail $Code.Package 'Криптографическая проверка пакета не пройдена.'};@{Root=$d.FullName;Sha=$sha}}
function Stop-Host([string]$root) {
  $root = [IO.Path]::GetFullPath($root).TrimEnd([char]92)
  $entry = [regex]::Escape((Join-Path $root 'host\run-buildbook-local-host.mjs'))
  $config = [regex]::Escape((Join-Path $root '.env'))
  $relativeEntry = '(?:\.\\)?host[\\/]run-buildbook-local-host\.mjs'
  foreach ($process in @(Get-Process node -ErrorAction SilentlyContinue)) {
    if ($process.SessionId -ne (Get-Process -Id $PID).SessionId) { continue }
    try {
      # Open a handle before reading the command line so a reused PID cannot
      # turn this into a request to stop an unrelated process.
      $null = $process.Handle
      $command = (Get-CimInstance Win32_Process -Filter ('ProcessId = ' + $process.Id)).CommandLine
    } catch { continue }
    if ($process.HasExited) { continue }
    if ($command -notmatch "(?:^|\s)`"?$entry`"?(?=\s|$)" -and
        ($command -notmatch "--env-file=`"?$config`"?(?=\s|$)" -or
         $command -notmatch "(?:^|\s)`"?$relativeEntry`"?(?=\s|$)")) { continue }

    Log 'Завершаем сеансы локального Buildbook перед установкой.'
    $request = Join-Path $root ('data\host-stop-' + $process.Id + '.request')
    try {
      New-Item -ItemType Directory -Path (Split-Path -Parent $request) -Force | Out-Null
      [IO.File]::WriteAllText($request, '')
      if (-not $process.WaitForExit(8000)) {
        Log 'Локальный хост не завершился штатно. Останавливаем его процесс.' 'WARN'
        if (-not $process.HasExited) { $process.Kill() }
        if (-not $process.WaitForExit(5000)) { throw 'Не удалось остановить локальный хост Buildbook.' }
      }
    } finally {
      Remove-Item -LiteralPath $request -Force -ErrorAction SilentlyContinue
      $process.Dispose()
    }
  }
}
function Copy-App([string]$s,[string]$d){New-Item $d -ItemType Directory -Force|Out-Null;& robocopy.exe $s $d /E /XJ /COPY:DAT /DCOPY:DAT /R:2 /W:1 /XD '.git' 'node_modules' 'data' 'updates' /XF '.env' 'local-host.log' '*.tmp'|Out-Null;if($LASTEXITCODE -gt 7){throw('Копирование завершилось с кодом robocopy '+$LASTEXITCODE)}}
function Start-Host([string]$r){
  $s = Join-Path $r 'scripts\start-buildbook-local-host.ps1'
  if (-not (Test-Path -LiteralPath $s -PathType Leaf)) { throw 'Не найден скрипт запуска локального хоста.' }
  $config = Join-Path $r '.env'
  $configuredPort = if (Test-Path -LiteralPath $config) { Get-BuildbookPort $r } else { 43127 }
  $selectedPort = $configuredPort
  $listeners = [Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners()
  if ($listeners | Where-Object { $_.Port -eq $configuredPort -and $_.Address.ToString() -in @('127.0.0.1','0.0.0.0','::') }) {
    $probe = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0)
    try {
      $probe.Start()
      $selectedPort = ([Net.IPEndPoint]$probe.LocalEndpoint).Port
    } finally { $probe.Stop() }
    Log "Порт $configuredPort занят. Buildbook запускается на свободном порту $selectedPort." 'WARN'
  }
  $startInfo = New-Object Diagnostics.ProcessStartInfo
  $startInfo.FileName = Join-Path ([Environment]::SystemDirectory) 'WindowsPowerShell\v1.0\powershell.exe'
  $startInfo.Arguments = '-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' + $s + '"'
  $startInfo.WorkingDirectory = $r
  $startInfo.UseShellExecute = $false
  $startInfo.CreateNoWindow = $true
  $startInfo.EnvironmentVariables['BUILDBOOK_LOCAL_API_PORT'] = [string]$selectedPort
  $launcher = [Diagnostics.Process]::Start($startInfo)
  for ($i = 0; $i -lt 45; $i++) {
    if ($launcher.HasExited) { throw ('Скрипт запуска хоста завершился с кодом ' + $launcher.ExitCode + '. Журнал: ' + (Join-Path $r 'data\local-host.log')) }
    if (Test-BuildbookReady $r $selectedPort) {
      if ($selectedPort -ne $configuredPort) {
        $text = [IO.File]::ReadAllText($config)
        $setting = "BUILDBOOK_LOCAL_API_PORT=$selectedPort"
        $pattern = '(?m)^[ \t]*BUILDBOOK_LOCAL_API_PORT[ \t]*=[^\r\n]*'
        if ($text -match $pattern) { $text = $text -replace $pattern, $setting }
        else { $text = $text.TrimEnd() + "`r`n$setting`r`n" }
        $pending = $config + '.' + [guid]::NewGuid().ToString('N') + '.tmp'
        try {
          New-Item -ItemType File -Path $pending | Out-Null
          Set-Acl -LiteralPath $pending -AclObject (Get-Acl -LiteralPath $config)
          [IO.File]::WriteAllText($pending, $text, [Text.UTF8Encoding]::new($false))
          [IO.File]::Replace($pending, $config, [NullString]::Value)
        } finally { Remove-Item -LiteralPath $pending -Force -ErrorAction SilentlyContinue }
      }
      $script:port = $selectedPort
      return $true
    }
    Start-Sleep -Seconds 1
  }
  Log 'Хост не ответил на проверку сессии. Проверьте data\local-host.log и занятость порта.' 'ERROR'
  return $false
}
try{New-Item $settingsDir -ItemType Directory -Force|Out-Null;try{$lockStream=[IO.File]::Open($lockPath,[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)}catch{Fail $Code.Locked 'Другой установщик Buildbook уже выполняется.'};Log 'Запущен установщик.';$install=Get-InstallRoot;Test-InstallPath $install; . (Join-Path $PSScriptRoot 'test-buildbook-ready.ps1');$existing=Test-Path (Join-Path $install 'buildbook-install.json');if(-not $existing -and (Test-Path -LiteralPath $install) -and @(Get-ChildItem -LiteralPath $install -Force).Count){throw 'Выберите пустую папку или папку зарегистрированной установки Buildbook.'};if($Mode -eq 'auto'){$Mode=if($existing){'update'}else{'install'}};if($Mode -eq 'uninstall'){Fail $Code.General 'Удаление запускается отдельным мастером.'};if(-not(Test-Node)){Fail $Code.Dependencies 'Требуется Node.js 22 LTS или новее.'};New-Item $tempRoot -ItemType Directory -Force|Out-Null;$pkg=Get-Package $tempRoot;$backupRoot=Join-Path $settingsDir ('backups\'+(Get-Date).ToString('yyyyMMdd-HHmmss'));if($existing){Copy-App $install $backupRoot;Log ('Резервная копия: '+$backupRoot)};Stop-Host $install|Out-Null;$old=$null;if(Test-Path (Join-Path $install 'buildbook-install.json')){try{$old=Get-Content (Join-Path $install 'buildbook-install.json') -Raw|ConvertFrom-Json}catch{}};$previousCommit=$null;if($old){$previousCommit=[string]$old.commit};$changed=$true;Copy-App $pkg.Root $install;$m=@{schemaVersion=2;application='Buildbook';version='main';repository=$repo;branch='main';commit=$pkg.Sha;previousCommit=$previousCommit;installPath=$install;installedAt=[DateTime]::UtcNow.ToString('o');updatedAt=[DateTime]::UtcNow.ToString('o');installerVersion='2.0.0';installationStatus='pending';hostPort=$port}|ConvertTo-Json;AtomicWrite (Join-Path $install 'buildbook-install.json') $m;if(-not $NoLaunch -and -not(Start-Host $install)){throw 'Локальный хост не подтвердил запуск.'};$m=$m|ConvertFrom-Json;$m.installationStatus='completed';$m.hostPort=$port;$m | Add-Member -NotePropertyName lastUpdateStatus -NotePropertyValue 'success';AtomicWrite (Join-Path $install 'buildbook-install.json') ($m|ConvertTo-Json);AtomicWrite $settingsPath (@{version=2;installPath=$install;updatedAt=[DateTime]::UtcNow.ToString('o')}|ConvertTo-Json);Log 'Установка завершена.' 'OK';if(-not $NoLaunch){try{Start-Process ('http://127.0.0.1:'+ $port +'/')}catch{Log 'Не удалось открыть браузер. Откройте Buildbook вручную.' 'WARN'}};exit $Code.Ok}catch{Log $_.Exception.Message 'ERROR';if($changed -and $backupRoot -and(Test-Path $backupRoot)){try{Stop-Host $install|Out-Null;Copy-App $backupRoot $install;if(-not $NoLaunch -and -not(Start-Host $install)){throw 'Предыдущий хост не подтвердил запуск.'};Log 'Выполнен откат.' 'WARN';exit $Code.Rollback}catch{Log 'Откат не удался.' 'ERROR';exit $Code.Restore}};Fail $Code.General $_.Exception.Message}finally{if($lockStream){$lockStream.Dispose()};if(-not $KeepTemp -and(Test-Path $tempRoot)){Remove-Item $tempRoot -Recurse -Force -ErrorAction SilentlyContinue}}
