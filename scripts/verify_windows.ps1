param(
  [string]$Flutter = '',
  [string[]]$Tests = @('integration_test/pptx_flow_test.dart', 'integration_test/app_flow_test.dart')
)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
if (!$Flutter) { $Flutter = Join-Path $env:USERPROFILE 'fvm/versions/3.47.5/bin/flutter.bat' }
# Do not rebuild/replace the executable currently open in the user's editor.
$source = Join-Path $projectRoot ('build/windows-check-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $source -Force | Out-Null
foreach ($directory in @('lib','assets','web','test','integration_test')) {
  Copy-Item -LiteralPath (Join-Path $projectRoot $directory) -Destination $source -Recurse
}
foreach ($name in @('pubspec.yaml','pubspec.lock','analysis_options.yaml','.fvmrc','.metadata')) {
  Copy-Item -LiteralPath (Join-Path $projectRoot $name) -Destination $source
}
$windowsFiles = Get-ChildItem -LiteralPath (Join-Path $projectRoot 'windows') -File -Recurse |
  Where-Object { $_.FullName -notmatch '[\\/]ephemeral[\\/]' }
foreach ($file in $windowsFiles) {
  $relative = $file.FullName.Substring($projectRoot.Length).TrimStart('\', '/')
  $destination = Join-Path $source $relative
  New-Item -ItemType Directory -Path (Split-Path -Parent $destination) -Force | Out-Null
  Copy-Item -LiteralPath $file.FullName -Destination $destination
}
$previousConverter = $env:LOCAL_PRESENTER_TEST_CONVERTER
try {
  $env:LOCAL_PRESENTER_TEST_CONVERTER = Join-Path $projectRoot 'build/runtime/libreoffice/program/soffice.com'
  Push-Location $source
  try {
    & $Flutter pub get
    if ($LASTEXITCODE -ne 0) { throw 'Falha ao preparar testes Windows.' }
    foreach ($test in $Tests) {
      & $Flutter test $test -d windows
      if ($LASTEXITCODE -ne 0) { throw "Teste Windows falhou: $test" }
    }
  } finally { Pop-Location }
  $output = Join-Path $source 'build/verification'
  if (Test-Path -LiteralPath $output) {
    $artifactOutput = Join-Path $projectRoot 'build/verification/windows'
    New-Item -ItemType Directory -Path $artifactOutput -Force | Out-Null
    Get-ChildItem -LiteralPath $output | Copy-Item -Destination $artifactOutput -Recurse -Force
  }
} finally { $env:LOCAL_PRESENTER_TEST_CONVERTER = $previousConverter }
Write-Output "Testes Windows concluídos em $source"
