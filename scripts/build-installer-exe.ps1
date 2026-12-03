param([string]$Configuration = 'Release')
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$project = Join-Path $repo 'installer\BuildbookSetup.csproj'
$out = Join-Path $repo 'dist\installer'
New-Item -ItemType Directory -Path $out -Force | Out-Null
dotnet publish $project -c $Configuration -r win-x64 --self-contained true -p:PublishSingleFile=true -p:IncludeNativeLibrariesForSelfExtract=true -o $out
if ($LASTEXITCODE -ne 0) { throw "Сборка установщика завершилась с кодом $LASTEXITCODE." }
$exe = Join-Path $out 'Buildbook-Setup.exe'
if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) { throw 'Buildbook-Setup.exe не был собран.' }
$hash = (Get-FileHash -LiteralPath $exe -Algorithm SHA256).Hash.ToLowerInvariant()
[IO.File]::WriteAllText((Join-Path $out 'Buildbook-Setup.exe.sha256'), ($hash + '  Buildbook-Setup.exe' + [Environment]::NewLine), (New-Object Text.UTF8Encoding($false)))
[IO.File]::WriteAllText((Join-Path $out 'build-info.json'), (@{ application='Buildbook'; artifact='Buildbook-Setup.exe'; sha256=$hash; configuration=$Configuration; target='win-x64'; builtAt=[DateTime]::UtcNow.ToString('o') } | ConvertTo-Json), (New-Object Text.UTF8Encoding($false)))
Write-Host ('Собран Buildbook-Setup.exe, SHA-256: ' + $hash)
