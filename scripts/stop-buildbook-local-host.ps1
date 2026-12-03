$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath((Split-Path -Parent $PSScriptRoot)).TrimEnd([char]92)
$stopped=$false
Get-Process node -ErrorAction SilentlyContinue|ForEach-Object{
  try{$w=Get-CimInstance Win32_Process -Filter ('ProcessId = '+$_.Id);if($w.CommandLine -and $w.CommandLine.Contains('host\run-buildbook-local-host.mjs') -and $w.CommandLine.IndexOf($root,[StringComparison]::OrdinalIgnoreCase) -ge 0){Stop-Process -Id $_.Id -Force;$stopped=$true}}catch{}
}
if($stopped){Start-Sleep -Seconds 1}
