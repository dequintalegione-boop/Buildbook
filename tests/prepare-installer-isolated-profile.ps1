param([string]$Root = '')
$ErrorActionPreference='Stop'
if(-not $Root){$Root=Join-Path $env:TEMP ('Buildbook-installer-isolated-'+[guid]::NewGuid().ToString('N'))}
$clean=Join-Path $Root 'clean';$installed=Join-Path $Root 'installed';$rollback=Join-Path $Root 'rollback'
foreach($path in @($clean,$installed,$rollback)){New-Item -ItemType Directory -Path (Join-Path $path 'data') -Force|Out-Null;Set-Content -LiteralPath (Join-Path $path 'data\profile.json') -Value '{"schemaVersion":1,"revision":1,"transactions":[]}' -Encoding UTF8;Set-Content -LiteralPath (Join-Path $path '.env') -Value 'BUILDBOOK_LOCAL_API_TOKEN=test-isolated-token-012345678901234567890123456789' -Encoding UTF8}
$marker=@{schemaVersion=2;application='Buildbook';repository='dequintalegione-boop/Buildbook';branch='main';commit=('0'*40);installPath=$installed;installationStatus='completed'}|ConvertTo-Json
Set-Content -LiteralPath (Join-Path $installed 'buildbook-install.json') -Value $marker -Encoding UTF8
Set-Content -LiteralPath (Join-Path $installed 'old-program-file.txt') -Value 'remove-me-on-manifest-update' -Encoding UTF8
Write-Output ([pscustomobject]@{Root=$Root;Clean=$clean;Installed=$installed;Rollback=$rollback}|ConvertTo-Json)
