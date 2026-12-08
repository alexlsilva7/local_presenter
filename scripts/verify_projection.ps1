param([string]$Flutter = '', [string]$Workspace = '')
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
if (!$Flutter) {
  $version = (Get-Content -LiteralPath (Join-Path $projectRoot '.fvmrc') | ConvertFrom-Json).flutter
  $Flutter = Join-Path $env:USERPROFILE "fvm/versions/$version/bin/flutter.bat"
}
if (!$Workspace) {
  $Workspace = Join-Path $projectRoot ('build/projection-check-' + [Guid]::NewGuid().ToString('N'))
  New-Item -ItemType Directory -Path $Workspace -Force | Out-Null
  foreach ($directory in @('lib', 'assets', 'web', 'integration_test')) {
    Copy-Item -LiteralPath (Join-Path $projectRoot $directory) -Destination $Workspace -Recurse
  }
  foreach ($file in @('pubspec.yaml', 'pubspec.lock', 'analysis_options.yaml', '.fvmrc', '.metadata')) {
    Copy-Item -LiteralPath (Join-Path $projectRoot $file) -Destination $Workspace
  }
  Get-ChildItem -LiteralPath (Join-Path $projectRoot 'windows') -File -Recurse |
    Where-Object { $_.FullName -notmatch '[\\/]ephemeral[\\/]' } |
    ForEach-Object {
      $relative = $_.FullName.Substring($projectRoot.Length).TrimStart('\', '/')
      $destination = Join-Path $Workspace $relative
      New-Item -ItemType Directory -Path (Split-Path -Parent $destination) -Force | Out-Null
      Copy-Item -LiteralPath $_.FullName -Destination $destination
    }
}
Push-Location $Workspace
try {
  & $Flutter build windows --debug --target integration_test/projection_native_check.dart
  if ($LASTEXITCODE -ne 0) { throw 'Falha ao compilar a verificação nativa.' }
} finally { Pop-Location }
$reportDirectory = Join-Path $projectRoot 'build/verification'
New-Item -ItemType Directory -Path $reportDirectory -Force | Out-Null
$report = Join-Path $reportDirectory 'projection-report.json'
if (Test-Path -LiteralPath $report) { Remove-Item -LiteralPath $report }
$process = Start-Process -FilePath (Join-Path $Workspace 'build/windows/x64/runner/Debug/apresentaqui.exe') -ArgumentList ('"' + $report + '"') -WorkingDirectory $Workspace -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $reportDirectory 'projection-stdout.log') -RedirectStandardError (Join-Path $reportDirectory 'projection-stderr.log')
if (!$process.WaitForExit(60000)) { $process.Kill($true); throw 'A verificação nativa excedeu 60 segundos.' }
if (!(Test-Path -LiteralPath $report)) {
  throw "A verificação nativa terminou com código $($process.ExitCode) sem gerar relatório. Confira projection-stderr.log."
}
$result = Get-Content -LiteralPath $report -Raw | ConvertFrom-Json
if ($result.result -ne 'passed') { throw "Falha na projeção: $($result.error). Relatório: $report" }
if ($process.ExitCode -ne 0) {
  throw "A verificação nativa terminou com código $($process.ExitCode) após escrever o relatório."
}
Write-Output "Projeção nativa verificada: $report (dois monitores simulados em um monitor físico)"
