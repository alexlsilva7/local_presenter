param([Parameter(Mandatory)][string]$ReleasePath)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$ReleasePath = (Resolve-Path -LiteralPath $ReleasePath).Path
if (!(Test-Path -LiteralPath (Join-Path $ReleasePath 'apresentaqui.exe'))) { throw 'Executável Windows não encontrado.' }
& (Join-Path $PSScriptRoot 'prepare_runtime.ps1')
$sourceRuntime = Join-Path $projectRoot 'build/runtime/libreoffice'
$runtime = Join-Path $ReleasePath 'runtime/libreoffice'
# Copy a pruned headless LibreOffice runtime for PPTX -> PDF conversion:
# skip duplicate folders, GUI icon/help/gallery/template bloat, bundled
# extensions (already bypassed via empty-extensions), and unused Java/shell helpers.
$excludedDirs = @(
  (Join-Path $sourceRuntime 'Fonts'),
  (Join-Path $sourceRuntime 'System'),
  (Join-Path $sourceRuntime 'System64'),
  (Join-Path $sourceRuntime 'help'),
  (Join-Path $sourceRuntime 'readmes'),
  (Join-Path $sourceRuntime 'share\extensions'),
  (Join-Path $sourceRuntime 'share\gallery'),
  (Join-Path $sourceRuntime 'share\template'),
  (Join-Path $sourceRuntime 'share\xpdfimport'),
  (Join-Path $sourceRuntime 'share\autotext'),
  (Join-Path $sourceRuntime 'share\wizards'),
  (Join-Path $sourceRuntime 'share\basic'),
  (Join-Path $sourceRuntime 'share\autocorr'),
  (Join-Path $sourceRuntime 'program\classes'),
  (Join-Path $sourceRuntime 'program\shlxthdl'),
  (Join-Path $sourceRuntime 'program\wizards')
)
$robocopyArgs = @(
  $sourceRuntime,
  $runtime,
  '/E', '/MT:16', '/COPY:DAT', '/DCOPY:DAT', '/R:2', '/W:1',
  '/NFL', '/NDL', '/NJH', '/NJS', '/NP',
  '/XD'
) + $excludedDirs
& "$env:WINDIR/System32/robocopy.exe" @robocopyArgs
if ($LASTEXITCODE -ge 8) { throw "Falha ao copiar o runtime: $LASTEXITCODE" }
# Prune GUI icon theme packs, embedded Python runtime, and non-PT/EN locale packs.
$configDir = Join-Path $runtime 'share/config'
if (Test-Path -LiteralPath $configDir) {
  Get-ChildItem -LiteralPath $configDir -Filter 'images_*.zip' -File | Remove-Item -Force
}
Get-ChildItem -LiteralPath (Join-Path $runtime 'program') -Filter 'python-core-*' -Directory -ErrorAction SilentlyContinue |
  Remove-Item -Recurse -Force
$pythonExe = Join-Path $runtime 'program/python.exe'
if (Test-Path -LiteralPath $pythonExe) { Remove-Item -LiteralPath $pythonExe -Force }
$resourceDir = Join-Path $runtime 'program/resource'
if (Test-Path -LiteralPath $resourceDir) {
  $keepLocales = @('en-US', 'pt-BR', 'pt', 'common')
  Get-ChildItem -LiteralPath $resourceDir -Directory |
    Where-Object { $_.Name -notin $keepLocales } |
    Remove-Item -Recurse -Force
}
$manifest = Join-Path $PSScriptRoot 'runtime-manifest.json'
if ((Get-FileHash -LiteralPath (Join-Path $runtime 'runtime-manifest.json')).Hash -ne (Get-FileHash -LiteralPath $manifest).Hash) { throw 'Manifesto do runtime incorreto.' }
Copy-Item -LiteralPath (Join-Path $projectRoot 'LEIA-ME.txt') -Destination $ReleasePath -Force
$licenseDir = Join-Path $ReleasePath 'licenses'
New-Item -ItemType Directory -Path $licenseDir -Force | Out-Null
Copy-Item -LiteralPath (Join-Path $projectRoot 'assets/fonts/OFL.txt') -Destination (Join-Path $licenseDir 'Inter-OFL.txt') -Force
$distPath = Join-Path $projectRoot 'dist'
New-Item -ItemType Directory -Path $distPath -Force | Out-Null
$appVersion = (Select-String -LiteralPath (Join-Path $projectRoot 'pubspec.yaml') -Pattern '^version:\s*([^\s+]+)').Matches[0].Groups[1].Value
$packagePath = Join-Path $distPath "Apresentaqui-Windows-$appVersion.zip"
$nextPackage = Join-Path $distPath "Apresentaqui-Windows-$appVersion.next.zip"
if (Test-Path -LiteralPath $nextPackage) { Remove-Item -LiteralPath $nextPackage }
Add-Type -AssemblyName System.IO.Compression.FileSystem
[System.IO.Compression.ZipFile]::CreateFromDirectory($ReleasePath, $nextPackage)
Move-Item -LiteralPath $nextPackage -Destination $packagePath -Force
$fullVersion = (Select-String -LiteralPath (Join-Path $projectRoot 'pubspec.yaml') -Pattern '^version:\s*(\S+)').Matches[0].Groups[1].Value
if ($fullVersion -ne $appVersion) {
  Copy-Item -LiteralPath $packagePath -Destination (Join-Path $distPath "Apresentaqui-Windows-$fullVersion.zip") -Force
}
Write-Output "Aplicativo: $ReleasePath/apresentaqui.exe"
Write-Output "Pacote portátil: $packagePath"
