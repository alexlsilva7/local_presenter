param([string]$Package = '')
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
if (!$Package) {
  $appVersion = (Select-String -LiteralPath (Join-Path $projectRoot 'pubspec.yaml') -Pattern '^version:\s*([^\s+]+)').Matches[0].Groups[1].Value
  $Package = Join-Path $projectRoot "dist/Apresentaqui-Windows-$appVersion.zip"
}
$verificationRoot = Join-Path (Join-Path $projectRoot 'build/verification') ('portable-' + [System.IO.Path]::GetFileNameWithoutExtension($Package))
New-Item -ItemType Directory -Path $verificationRoot -Force | Out-Null
$unpackRoot = Join-Path $verificationRoot ('portable-' + [Guid]::NewGuid().ToString('N'))
Add-Type -AssemblyName System.IO.Compression.FileSystem
[System.IO.Compression.ZipFile]::ExtractToDirectory($Package, $unpackRoot)
$packageHash = (Get-FileHash -LiteralPath $Package -Algorithm SHA256).Hash
$cases = @(
  @{ Name = 'pdf'; Input = 'test/fixtures/sample.pdf'; Slides = 2; Frames = 2; Timeout = 45 },
  @{ Name = 'pptx'; Input = 'test/fixtures/transactions.pptx'; Slides = 18; Frames = 27; Timeout = 360 }
)
foreach ($case in $cases) {
  $reportPath = Join-Path $verificationRoot ("portable-" + $case.Name + '-report.json')
  $fixturePath = Join-Path $projectRoot $case.Input
  $start = [System.Diagnostics.ProcessStartInfo]::new()
  $start.FileName = Join-Path $unpackRoot 'apresentaqui.exe'
  if (!(Test-Path -LiteralPath $start.FileName)) {
    $start.FileName = Join-Path $unpackRoot 'local_presenter.exe'
  }
  $start.WorkingDirectory = $env:TEMP
  $start.UseShellExecute = $false
  $start.CreateNoWindow = $true
  $start.WindowStyle = [System.Diagnostics.ProcessWindowStyle]::Hidden
  $start.RedirectStandardOutput = $true
  $start.RedirectStandardError = $true
  if ($start.ArgumentList -ne $null) {
    $start.ArgumentList.Add('--self-check')
    $start.ArgumentList.Add($fixturePath)
    $start.ArgumentList.Add($reportPath)
  } else {
    $start.Arguments = '--self-check "' + $fixturePath + '" "' + $reportPath + '"'
  }
  $start.Environment['PATH'] = "$env:WINDIR\System32;$env:WINDIR"
  foreach ($key in @('FLUTTER_ROOT', 'DART_SDK', 'PUB_CACHE')) { $start.Environment.Remove($key) | Out-Null }
  $process = [System.Diagnostics.Process]::Start($start)
  $stdout = $process.StandardOutput.ReadToEndAsync()
  $stderr = $process.StandardError.ReadToEndAsync()
  $deadline = [DateTime]::UtcNow.AddSeconds($case.Timeout)
  while (!$process.WaitForExit(1000)) {
    if ([DateTime]::UtcNow -gt $deadline) {
      $process.Kill($true)
      throw "O diagnóstico $($case.Name) excedeu $($case.Timeout) segundos."
    }
  }
  $stdout.Result | Set-Content -LiteralPath (Join-Path $verificationRoot ("portable-" + $case.Name + '-stdout.log'))
  $stderr.Result | Set-Content -LiteralPath (Join-Path $verificationRoot ("portable-" + $case.Name + '-stderr.log'))
  if ($process.ExitCode -ne 0) { throw "O pacote terminou com código $($process.ExitCode). Confira $reportPath e os logs." }
  $report = Get-Content -LiteralPath $reportPath -Raw | ConvertFrom-Json
  if ($report.result -ne 'passed' -or $report.slides -ne $case.Slides -or $report.frames -ne $case.Frames) { throw "Contagem incorreta no diagnóstico $($case.Name)." }
  if ($case.Name -eq 'pptx' -and $report.stepIndex -ne 1) { throw 'O diagnóstico PPTX não confirmou a etapa animada.' }
  $report | Add-Member -NotePropertyName isolatedPath -NotePropertyValue $true
  $report | Add-Member -NotePropertyName packageSHA256 -NotePropertyValue $packageHash
  $report | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $reportPath -Encoding utf8
  Write-Output "Pacote portátil verificado ($($case.Name)): $reportPath"
}
