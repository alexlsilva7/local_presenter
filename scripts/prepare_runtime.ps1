param([string]$Cache = '')
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$manifestPath = Join-Path $PSScriptRoot 'runtime-manifest.json'
$manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
if (!$Cache) { $Cache = Join-Path $projectRoot 'build/runtime-downloads' }
New-Item -ItemType Directory -Path $Cache -Force | Out-Null
$runtime = Join-Path $projectRoot 'build/runtime/libreoffice'
$stamp = Join-Path $runtime 'runtime-manifest.json'

function Get-VerifiedFile([string]$Url, [string]$Destination, [string]$SHA256) {
  if (!(Test-Path -LiteralPath $Destination)) {
    & curl.exe --fail --location --retry 2 --silent --show-error --output $Destination $Url
    if ($LASTEXITCODE -ne 0) { throw "Falha no download: $Url" }
  }
  if ((Get-FileHash -LiteralPath $Destination -Algorithm SHA256).Hash -ne $SHA256) {
    throw "Checksum incorreto: $Destination. Remova esse arquivo e tente novamente."
  }
}

if (Test-Path -LiteralPath $stamp) {
  if ((Get-FileHash -LiteralPath $stamp).Hash -ne (Get-FileHash -LiteralPath $manifestPath).Hash) {
    throw 'O runtime em build/runtime/libreoffice pertence a outro manifesto. Mova essa pasta e prepare novamente.'
  }
  if (!(Test-Path -LiteralPath (Join-Path $runtime 'program/soffice.com'))) { throw 'Runtime incompleto.' }
  Write-Output "Runtime verificado: $runtime"
  return
}
if (Test-Path -LiteralPath $runtime) { throw 'Runtime sem manifesto. Mova build/runtime/libreoffice e prepare novamente.' }
$msi = Join-Path $Cache "LibreOffice_$($manifest.version)_Win_x86-64.msi"
Get-VerifiedFile $manifest.url $msi $manifest.sha256
$staging = Join-Path $projectRoot ('build/runtime-extract-' + [Guid]::NewGuid().ToString('N'))
$log = Join-Path $Cache 'extract.log'
$process = Start-Process -FilePath "$env:WINDIR/System32/msiexec.exe" -ArgumentList @('/a', ('"' + $msi + '"'), '/qn', ('TARGETDIR="' + $staging + '"'), '/l*v', ('"' + $log + '"')) -WindowStyle Hidden -PassThru -Wait
if ($process.ExitCode -ne 0) { throw "Extração administrativa do MSI falhou: $($process.ExitCode). Confira $log" }
if (!(Test-Path -LiteralPath (Join-Path $staging 'program/soffice.com'))) { throw 'Extração do LibreOffice incompleta.' }
# Move only this explicitly verified, newly-created directory within build/.
$allowedBuild = [System.IO.Path]::GetFullPath((Join-Path $projectRoot 'build')) + [System.IO.Path]::DirectorySeparatorChar
if (![System.IO.Path]::GetFullPath($staging).StartsWith($allowedBuild, [StringComparison]::OrdinalIgnoreCase) -or ![System.IO.Path]::GetFullPath($runtime).StartsWith($allowedBuild, [StringComparison]::OrdinalIgnoreCase)) { throw 'Destino fora de build.' }
New-Item -ItemType Directory -Path (Split-Path -Parent $runtime) -Force | Out-Null
Move-Item -LiteralPath $staging -Destination $runtime
# The administrative MSI is an extraction byproduct, not part of the runtime.
Remove-Item -LiteralPath (Join-Path $runtime ([System.IO.Path]::GetFileName($msi))) -ErrorAction SilentlyContinue
$fontsDir = Join-Path $runtime 'share/fonts/truetype'
New-Item -ItemType Directory -Path $fontsDir -Force | Out-Null
if (Test-Path -LiteralPath (Join-Path $runtime 'Fonts')) {
  Get-ChildItem -LiteralPath (Join-Path $runtime 'Fonts') -File | Copy-Item -Destination $fontsDir -Force
}
Get-ChildItem -LiteralPath (Join-Path $runtime 'System64') -Filter '*.dll' |
  Copy-Item -Destination (Join-Path $runtime 'program') -Force
foreach ($font in $manifest.fonts) {
  $cached = Join-Path $Cache $font.name
  Get-VerifiedFile $font.url $cached $font.sha256
  $destination = Join-Path $runtime $font.target
  New-Item -ItemType Directory -Path (Split-Path -Parent $destination) -Force | Out-Null
  Copy-Item -LiteralPath $cached -Destination $destination -Force
}
Copy-Item -LiteralPath $manifestPath -Destination $stamp
Write-Output "Runtime preparado: $runtime"
