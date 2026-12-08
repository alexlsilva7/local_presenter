param(
  [string]$Flutter = '',
  [switch]$WebOnly
)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($Flutter)) {
  $flutterCommand = Get-Command flutter -ErrorAction SilentlyContinue
  if ($flutterCommand) { $Flutter = $flutterCommand.Source }
  else {
    $sdkVersion = (Get-Content -LiteralPath (Join-Path $projectRoot '.fvmrc') | ConvertFrom-Json).flutter
    $Flutter = Join-Path $env:USERPROFILE "fvm/versions/$sdkVersion/bin/flutter.bat"
    if (!(Test-Path -LiteralPath $Flutter)) {
      throw 'Flutter não encontrado. Instale o SDK indicado em .fvmrc ou informe -Flutter com o caminho de flutter.bat.'
    }
  }
}
Push-Location $projectRoot
try {
  & $Flutter pub get
  if ($LASTEXITCODE -ne 0) { throw 'Falha ao obter dependências.' }
  & $Flutter build web --release --target lib/main_viewer.dart --no-web-resources-cdn --no-wasm-dry-run
  if ($LASTEXITCODE -ne 0) { throw 'Falha ao compilar o visualizador.' }
  $viewerBuild = (Get-FileHash -LiteralPath (Join-Path $projectRoot 'build/web/main.dart.js') -Algorithm SHA256).Hash.ToLowerInvariant()
  $bootstrapPath = Join-Path $projectRoot 'build/web/flutter_bootstrap.js'
  $bootstrap = [System.IO.File]::ReadAllText($bootstrapPath).Replace('__LOCAL_PRESENTER_VIEWER_BUILD__', $viewerBuild)
  [System.IO.File]::WriteAllText($bootstrapPath, $bootstrap, [System.Text.UTF8Encoding]::new($false))
  $indexPath = Join-Path $projectRoot 'build/web/index.html'
  $indexHtml = [System.IO.File]::ReadAllText($indexPath).Replace('src="flutter_bootstrap.js"', ('src="flutter_bootstrap.js?build=' + $viewerBuild + '"'))
  [System.IO.File]::WriteAllText($indexPath, $indexHtml, [System.Text.UTF8Encoding]::new($false))
  [System.IO.File]::WriteAllText((Join-Path $projectRoot 'build/web/viewer-build.json'), (@{ build = $viewerBuild; protocol = 3 } | ConvertTo-Json -Compress), [System.Text.UTF8Encoding]::new($false))
  # Strip unused web assets: the student viewer renders PNG/JPEG slides (never PDF)
  # and runs the JS/CanvasKit build (not Skwasm/Wasm).
  $unusedPdfrx = Join-Path $projectRoot 'build/web/assets/packages/pdfrx'
  if (Test-Path -LiteralPath $unusedPdfrx) {
    Remove-Item -LiteralPath $unusedPdfrx -Recurse -Force
  }
  $canvaskitDir = Join-Path $projectRoot 'build/web/canvaskit'
  if (Test-Path -LiteralPath $canvaskitDir) {
    Get-ChildItem -LiteralPath $canvaskitDir -Recurse -File |
      Where-Object { $_.Name -like 'skwasm*' -or $_.Name -like 'wimp*' } |
      Remove-Item -Force
  }
  Add-Type -AssemblyName System.IO.Compression.FileSystem
  foreach ($asset in Get-ChildItem -LiteralPath (Join-Path $projectRoot 'build/web') -File -Recurse |
      Where-Object { $_.Length -ge 1024 -and $_.Extension -in '.js', '.wasm', '.html', '.json', '.svg' }) {
    $inputStream = $asset.OpenRead()
    try {
      $outputStream = [IO.File]::Create($asset.FullName + '.gz')
      try {
        $gzipStream = [IO.Compression.GZipStream]::new($outputStream, [IO.Compression.CompressionLevel]::Optimal)
        try { $inputStream.CopyTo($gzipStream) } finally { $gzipStream.Dispose() }
      } finally { $outputStream.Dispose() }
    } finally { $inputStream.Dispose() }
    # Store only the pre-compressed .gz asset in viewer.zip; LanServerService
    # serves it directly to gzip clients and decodes on the fly if needed.
    Remove-Item -LiteralPath $asset.FullName -Force
  }
  $archivePath = Join-Path $projectRoot 'assets/viewer.zip'
  $stagingArchive = Join-Path $projectRoot 'assets/viewer.next.zip'
  if (Test-Path -LiteralPath $stagingArchive) { Remove-Item -LiteralPath $stagingArchive }
  [System.IO.Compression.ZipFile]::CreateFromDirectory((Join-Path $projectRoot 'build/web'), $stagingArchive)
  Move-Item -LiteralPath $stagingArchive -Destination $archivePath -Force
  if (!$WebOnly) {
    & (Join-Path $PSScriptRoot 'prepare_runtime.ps1')
    # A user may be running the previous build. Compile from an isolated source
    # copy so packaging never needs to close or replace that running executable.
    $windowsSource = Join-Path $projectRoot ('build/package-source-' + [Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $windowsSource -Force | Out-Null
    foreach ($directory in @('lib', 'assets', 'web')) {
      Copy-Item -LiteralPath (Join-Path $projectRoot $directory) -Destination $windowsSource -Recurse
    }
    foreach ($sourceFile in @('pubspec.yaml', 'pubspec.lock', 'analysis_options.yaml', '.fvmrc', '.metadata')) {
      Copy-Item -LiteralPath (Join-Path $projectRoot $sourceFile) -Destination $windowsSource
    }
    # Skip generated SDK/plugin links under windows/flutter/ephemeral.
    $windowsFiles = Get-ChildItem -LiteralPath (Join-Path $projectRoot 'windows') -File -Recurse |
      Where-Object { $_.FullName -notmatch '[\\/]ephemeral[\\/]' }
    foreach ($sourceFile in $windowsFiles) {
      $relative = $sourceFile.FullName.Substring($projectRoot.Length).TrimStart('\', '/')
      $destination = Join-Path $windowsSource $relative
      New-Item -ItemType Directory -Path (Split-Path -Parent $destination) -Force | Out-Null
      Copy-Item -LiteralPath $sourceFile.FullName -Destination $destination
    }
    Push-Location $windowsSource
    try {
      & $Flutter pub get
      if ($LASTEXITCODE -ne 0) { throw 'Falha ao preparar a compilação isolada.' }
      & $Flutter build windows --release
      if ($LASTEXITCODE -ne 0) { throw 'Falha ao compilar o aplicativo Windows.' }
    } finally { Pop-Location }
    $releasePath = Join-Path $windowsSource 'build/windows/x64/runner/Release'
    # Bundle the official app-local Microsoft CRT so the portable package does
    # not require Visual Studio or a separately installed C++ redistributable.
    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
    if (!(Test-Path -LiteralPath $vswhere)) { throw 'vswhere não encontrado para localizar o runtime C++ redistribuível.' }
    $visualStudio = & $vswhere -latest -products '*' -property installationPath
    $crtRoot = Join-Path $visualStudio 'VC/Redist/MSVC'
    $crt = Get-ChildItem -LiteralPath $crtRoot -Directory |
      Where-Object Name -Match '^\d+\.' | Sort-Object Name -Descending |
      ForEach-Object { Get-ChildItem -LiteralPath (Join-Path $_.FullName 'x64') -Directory -ErrorAction SilentlyContinue } |
      Where-Object Name -Like 'Microsoft.VC*.CRT' | Select-Object -First 1
    if (!$crt) { throw 'Runtime C++ x64 não encontrado na instalação do Visual Studio.' }
    Get-ChildItem -LiteralPath $crt.FullName -Filter '*.dll' |
      Copy-Item -Destination $releasePath -Force
    & (Join-Path $PSScriptRoot 'package_windows.ps1') -ReleasePath $releasePath
  }
} finally { Pop-Location }
