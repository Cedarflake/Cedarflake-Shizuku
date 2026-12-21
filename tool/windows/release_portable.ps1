#requires -Version 7.3
# Versions and sources are pinned independently. Only the generic corrected
# Velopack engine is extracted from Ame, never its application or branding.
$script:EngineDigest = '5afda331ca7c9940a17178bc9878a6acec95cd5a0a74b3e3c133fabd67b7cb1c'
function Get-ShizukuArchive([string]$Url, [string]$Digest, [long]$Length) {
  $cache = Join-Path $PSScriptRoot '../../build/toolchains'
  [void][IO.Directory]::CreateDirectory($cache)
  $file = Join-Path $cache ([IO.Path]::GetFileName($Url))
  if (!(Test-Path -LiteralPath $file)) {
    $partial = "$file.$([guid]::NewGuid().ToString('N')).partial"
    Invoke-WebRequest -Uri $Url -OutFile $partial -TimeoutSec 360 -MaximumRetryCount 2
    if ((Get-Item -LiteralPath $partial).Length -ne $Length -or
        (Get-FileHash -LiteralPath $partial).Hash -ine $Digest) { throw "Download differs from pin: $Url" }
    [IO.File]::Move($partial, $file)
  }
  $item = Get-Item -LiteralPath $file
  if ($item.LinkType -or $item.Length -ne $Length -or
      (Get-FileHash -LiteralPath $file).Hash -ine $Digest) { throw "Invalid tool archive: $file" }
  return $item.FullName
}

function Get-ShizukuZipDigest($Zip, [string]$Name) {
  $entry = $Zip.GetEntry($Name)
  if (!$entry) { throw "Missing ZIP entry: $Name" }
  $stream = $entry.Open()
  try { return (Get-FileHash -Algorithm SHA256 -InputStream $stream).Hash }
  finally { $stream.Dispose() }
}

function New-ShizukuPortable {
  param([string]$Payload, [string]$Version, [string]$OutputDirectory, [string]$Work)
  $cli = Get-ShizukuArchive 'https://github.com/velopack/velopack/releases/download/1.2.161/vpk.1.2.161.nupkg' '2b56ce117f803fc70c103cb423bd040e395e40370f6ff6e10818e9ff9c26a323' 146884263
  $archive = Get-ShizukuArchive 'https://github.com/Cedarflake/Cedarflake-Ame/releases/download/v0.1.0-beta.8/Cedarflake-Ame-v0.1.0-beta.8-windows-x64-portable.zip' 'e838e0cff3d201061d70640f43f81cd0008c9bf226fd8286369e87bf57f222f5' 55937393
  $tools = Join-Path $Work 'vpk'
  $generated = Join-Path $Work 'output'
  [IO.Compression.ZipFile]::ExtractToDirectory($cli, $tools)
  $engine = Join-Path $tools 'vendor/update_x64.exe'
  $inputZip = [IO.Compression.ZipFile]::OpenRead($archive)
  try {
    $name = 'Cedarflake-Ame/Update.exe'
    if ((Get-ShizukuZipDigest $inputZip $name) -ine $script:EngineDigest) { throw 'Unexpected Velopack engine.' }
    [IO.Compression.ZipFileExtensions]::ExtractToFile($inputZip.GetEntry($name), $engine, $true)
  } finally { $inputZip.Dispose() }

  $pack = Join-Path $Work 'portable'
  Copy-Item -LiteralPath $Payload -Destination $pack -Recurse
  Copy-Item -LiteralPath (Join-Path $PSScriptRoot '../../windows/updater/Velopack-LICENSE.txt') -Destination (Join-Path $pack 'data/licenses')
  $env:VELOPACK_TEMP = Join-Path $Work 'temporary'
  [void][IO.Directory]::CreateDirectory($env:VELOPACK_TEMP)
  $parameters = @('pack', '--packId', 'CedarflakeShizuku', '--packVersion', $Version,
    '--packDir', $pack, '--outputDir', $generated, '--mainExe', 'cedarflake_shizuku.exe',
    '--packTitle', 'Cedarflake Shizuku', '--packAuthors', 'Cedarflake',
    '--runtime', 'win-x64', '--channel', 'win-x64', '--delta', 'None', '--noInst',
    '--exclude', '(?!)', '--noDefaultExclude', '--skipVeloAppCheck', '--shortcuts', 'None',
    '--skip-updates', '--legacyConsole', '--yes')
  & dotnet (Join-Path $tools 'tools/net8.0/any/vpk.dll') @parameters | Out-Host
  if ($LASTEXITCODE) { throw 'Velopack could not build the portable update.' }
  $zips = @(Get-ChildItem -LiteralPath $generated -File -Filter '*.zip')
  $packages = @(Get-ChildItem -LiteralPath $generated -File -Filter '*-full.nupkg')
  if ($zips.Count -ne 1 -or $packages.Count -ne 1) { throw 'Ambiguous portable package.' }
  $zipPath = Join-Path $OutputDirectory "Cedarflake-Shizuku-v$Version-windows-x64.zip"
  $fullPath = Join-Path $OutputDirectory "CedarflakeShizuku-$Version-full.nupkg"
  $zip = [IO.Compression.ZipFile]::OpenRead($zips[0].FullName)
  $full = [IO.Compression.ZipFile]::OpenRead($packages[0].FullName)
  try {
    $expected = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($file in Get-ChildItem -LiteralPath $pack -File -Recurse -Force) {
      $relative = [IO.Path]::GetRelativePath($pack, $file.FullName).Replace('\', '/')
      $hash = (Get-FileHash -LiteralPath $file.FullName).Hash
      if (!$expected.Add("current/$relative") -or
          (Get-ShizukuZipDigest $zip "current/$relative") -cne $hash -or
          (Get-ShizukuZipDigest $full "lib/app/$relative") -cne $hash) {
        throw "Portable payload mismatch: $relative"
      }
    }
    foreach ($entry in '.portable', 'Cedarflake Shizuku.exe', 'Update.exe', 'current/sq.version') {
      [void]$expected.Add($entry)
    }
    if ((Get-ShizukuZipDigest $zip 'Update.exe') -ine $script:EngineDigest -or
        (Get-ShizukuZipDigest $full 'lib/app/Squirrel.exe') -ine $script:EngineDigest -or
        (Get-ShizukuZipDigest $zip 'current/sq.version') -cne (Get-ShizukuZipDigest $full 'lib/app/sq.version') -or
        (Get-ShizukuZipDigest $zip 'Cedarflake Shizuku.exe') -cne (Get-ShizukuZipDigest $full 'lib/app/Cedarflake Shizuku_ExecutionStub.exe')) {
      throw 'Portable version, launcher or engine mismatch.'
    }
    $envelope = [IO.Compression.ZipFile]::Open($zipPath, 'Create')
    try {
      foreach ($entry in $zip.Entries) {
        if (!$entry.Name) { continue }
        if (!$expected.Remove($entry.FullName)) { throw "Unexpected portable file: $($entry.FullName)" }
        $dest = $envelope.CreateEntry("Cedarflake-Shizuku/$($entry.FullName)", 'Optimal')
        $reader = $entry.Open()
        $writer = $dest.Open()
        try { $reader.CopyTo($writer) } finally { $reader.Dispose(); $writer.Dispose() }
      }
      if ($expected.Count) { throw 'Portable archive is incomplete.' }
    } finally { $envelope.Dispose() }
  } finally { $full.Dispose(); $zip.Dispose() }
  Copy-Item -LiteralPath $packages[0].FullName -Destination $fullPath
  return @{ Archive = $zipPath; Package = $fullPath }
}
