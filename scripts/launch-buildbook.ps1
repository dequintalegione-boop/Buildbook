$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$port=43127
function Test-HostReady{try{$envText=Get-Content (Join-Path $root '.env') -Raw -ErrorAction Stop;$m=[regex]::Match($envText,'(?m)^BUILDBOOK_LOCAL_API_TOKEN=(.+)$');if(-not $m.Success){return $false};$r=Invoke-WebRequest ('http://127.0.0.1:'+ $port +'/api/health') -Headers @{Authorization='Bearer '+$m.Groups[1].Value.Trim()} -UseBasicParsing -TimeoutSec 2;$body=$r.Content|ConvertFrom-Json;return($r.StatusCode -eq 200 -and $body.ok -eq $true -and $body.service -eq 'buildbook-local-host')}catch{return $false}}
if(-not(Test-HostReady)){
  $start=Join-Path $root 'scripts\start-buildbook-local-host.ps1'
  if(-not(Test-Path $start)){throw 'Не найден скрипт запуска Buildbook.'}
  Start-Process powershell.exe ('-NoLogo -NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File "'+$start+'"') -WorkingDirectory $root -WindowStyle Hidden|Out-Null
  for($i=0;$i -lt 45;$i++){if(Test-HostReady){break};Start-Sleep 1}
}
if(-not(Test-HostReady)){throw 'Локальный хост Buildbook не запустился. Подробности находятся в data\local-host.log.'}
Start-Process ('http://127.0.0.1:'+ $port +'/')
