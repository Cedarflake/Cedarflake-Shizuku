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
  param([string]$Directory, [string]$Version, [int]$Build, [string]$Commit, [long]$RunId)
  $names = Get-ShizukuWindowsRelease $Version
  $index = 'shizuku-update-windows-x64.json'
  $files = @(Get-ChildItem -LiteralPath $Directory -Recurse -File -Force)
  $manifest = @($files | Where-Object Name -CEQ $index)
  if ($files.Count -ne 4 -or $manifest.Count -ne 1 -or $manifest[0].Length -gt 32KB -or $manifest[0].LinkType) {
    throw 'Expected exactly the update manifest, MSI, ZIP and full update package.'
  }
  $data = Get-Content -LiteralPath $manifest[0].FullName -Raw -Encoding utf8 | ConvertFrom-Json -AsHashtable
  if ($data.schema -ne 1 -or $data.repository -cne 'Cedarflake/Cedarflake-Shizuku' -or
      $data.version -cne $Version -or $data.build -ne $Build -or $data.architecture -cne 'x64' -or
      $data.commit -cne $Commit -or $data.run_id -ne $RunId -or $data.tag -cne "v$Version" -or
      $data.channel -cne 'alpha' -or ($RunId -gt 0 -and ($data.local_changes -ne $false -or $data.run_attempt -lt 1)) -or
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
  $manifest[0].FullName
  foreach ($key in $names.Keys) {
    $path = Join-Path $manifest[0].DirectoryName $names[$key]
    $expected = Get-ShizukuAsset $path
    foreach ($field in $expected.Keys) {
      if ($data[$key][$field] -cne $expected[$field]) { throw "Windows asset mismatch: $key.$field" }
    }
    $path
  }
}
