#requires -Version 7.3

function Get-ShizukuWindowsRelease([string]$Version) {
  return [ordered]@{
    installed = "Cedarflake-Shizuku-v$Version-windows-x64.msi"
    archive = "Cedarflake-Shizuku-v$Version-windows-x64.zip"
    portable = "CedarflakeShizuku-$Version-full.nupkg"
  }
}

function Get-ShizukuAsset([string]$Path) {
  $file = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
  if ($file.PSIsContainer -or $file.LinkType -or $file.Length -lt 1 -or $file.Length -gt 512MB) {
    throw "Unexpected update asset: $Path"
  }
  return [ordered]@{
    file_name = $file.Name
    size = $file.Length
    sha256 = (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
  }
}

function Get-ShizukuWindowsFiles {
  param([string[]]$Directory, [string]$Version, [int]$Build, [string]$Commit, [long]$RunId)
  if ($Version -cnotmatch '^[0-9]+\.[0-9]+\.[0-9]+-(alpha|beta)\.[1-9][0-9]*$') {
    throw 'Expected a numbered alpha or beta version.'
  }
  $channel = $Matches[1]
  $names = Get-ShizukuWindowsRelease $Version
  $index = 'shizuku-update-windows-x64.json'
  $files = @(Get-ChildItem -LiteralPath $Directory -Recurse -File -Force)
  $manifest = @($files | Where-Object Name -CEQ $index)
  $preview = @($files | Where-Object Name -CEQ 'shizuku-msix-test-windows-x64.json')
  if ($files.Count -ne 6 -or $manifest.Count -ne 1 -or $preview.Count -ne 1 -or
      $manifest[0].Length -gt 32KB -or $preview[0].Length -gt 32KB -or $manifest[0].LinkType -or $preview[0].LinkType) {
    throw 'Expected the two manifests, MSI, ZIP, full update package and unsigned MSIX.'
  }
  $data = Get-Content -LiteralPath $manifest[0].FullName -Raw -Encoding utf8 | ConvertFrom-Json -AsHashtable
  if ($data.schema -ne 1 -or $data.repository -cne 'Cedarflake/Cedarflake-Shizuku' -or
      $data.version -cne $Version -or $data.build -ne $Build -or $data.architecture -cne 'x64' -or
      $data.commit -cne $Commit -or $data.run_id -ne $RunId -or $data.tag -cne "v$Version" -or
      $data.channel -cne $channel -or ($RunId -gt 0 -and ($data.local_changes -ne $false -or $data.run_attempt -lt 1)) -or
      $data.Contains('msix') -or $data.payload_sha256 -cnotmatch '^[a-f0-9]{64}$') {
    throw 'The Windows update manifest does not match this build.'
  }
  $versionNumbers = $Version.Split('.')
  $productVersion = "$($versionNumbers[0]).$($versionNumbers[1]).$Build"
  if ($data.installed.product_version -cne $productVersion -or
      $data.installed.upgrade_code -cne '{22A53233-99C6-4A97-B3E2-CDCC6D7197D5}' -or
      $data.portable.engine_sha256 -cnotmatch '^[a-f0-9]{64}$') {
    throw 'Invalid Windows package identity.'
  }
  # Keep the preview out of the in-app update index, but require the same CI payload.
  $test = Get-Content -LiteralPath $preview[0].FullName -Raw -Encoding utf8 | ConvertFrom-Json -AsHashtable
  foreach ($field in 'schema','repository','tag','version','build','channel','architecture','commit',
                     'run_id','run_attempt','local_changes','payload_sha256') {
    if (!$test.Contains($field) -or $test[$field] -cne $data[$field]) { throw "MSIX build mismatch: $field" }
  }
  $msix = Join-Path $preview[0].DirectoryName "Cedarflake-Shizuku-v$Version-windows-x64-unsigned.msix"
  $package = Get-ShizukuAsset $msix
  foreach ($field in $package.Keys) {
    if ($test.msix[$field] -cne $package[$field]) { throw "MSIX asset mismatch: $field" }
  }
  if ($test.msix.signed -isnot [bool] -or $test.msix.signed -or
      $test.msix.name -cne 'Cedarflake.Shizuku.Preview' -or $test.msix.package_version -cne "$productVersion.0" -or
      $test.msix.publisher -cne 'CN=Cedarflake, OID.2.25.311729368913984317654407730594956997722=1') {
    throw 'Expected the unsigned Shizuku preview identity.'
  }
  $zip = [IO.Compression.ZipFile]::OpenRead($msix)
  try {
    if ($zip.GetEntry('AppxSignature.p7x')) { throw 'Unexpected MSIX signature.' }
    $reader = [IO.StreamReader]::new($zip.GetEntry('AppxManifest.xml').Open())
    try { $identity = ([xml]$reader.ReadToEnd()).Package.Identity } finally { $reader.Dispose() }
    if ($identity.Name -cne $test.msix.name -or $identity.Publisher -cne $test.msix.publisher -or
        $identity.Version -cne $test.msix.package_version -or $identity.ProcessorArchitecture -cne 'x64') {
      throw 'MSIX contents differ from the preview manifest.'
    }
  } finally { $zip.Dispose() }
  $manifest[0].FullName
  $preview[0].FullName
  $msix
  foreach ($key in $names.Keys) {
    $path = Join-Path $manifest[0].DirectoryName $names[$key]
    $expected = Get-ShizukuAsset $path
    foreach ($field in $expected.Keys) {
      if ($data[$key][$field] -cne $expected[$field]) { throw "Windows asset mismatch: $key.$field" }
    }
    $path
  }
}
