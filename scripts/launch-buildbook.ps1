$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'test-buildbook-ready.ps1')
function Test-HostReady { Test-BuildbookReady $root }
if(-not(Test-HostReady)){
  $start=Join-Path $root 'scripts\start-buildbook-local-host.ps1'
  if(-not(Test-Path $start)){throw 'Не найден скрипт запуска Buildbook.'}
  Start-Process powershell.exe ('-NoLogo -NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File "'+$start+'"') -WorkingDirectory $root -WindowStyle Hidden|Out-Null
  for($i=0;$i -lt 45;$i++){if(Test-HostReady){break};Start-Sleep 1}
}
if(-not(Test-HostReady)){throw 'Локальный хост Buildbook не запустился. Подробности находятся в data\local-host.log.'}
Start-Process ('http://127.0.0.1:' + (Get-BuildbookPort $root) + '/')
