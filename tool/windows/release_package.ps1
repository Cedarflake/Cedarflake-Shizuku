#requires -Version 7.3
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Payload, [switch]$AcceptWixBinaryEula)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
. "$PSScriptRoot/release_installer.ps1"
. "$PSScriptRoot/release_portable.ps1"
. "$PSScriptRoot/release_manifest.ps1"

$root = (Resolve-Path -LiteralPath "$PSScriptRoot/../..").Path
$buildRoot = Join-Path $root 'build'
$Payload = (Get-Item -LiteralPath $Payload).FullName
Assert-ShizukuInstallerPath $Payload $buildRoot
$out = Split-Path -Parent (Split-Path -Parent $Payload)
Assert-ShizukuInstallerPath $out $buildRoot
$versionLine = (Select-String -LiteralPath "$root/pubspec.yaml" -Pattern '^version:').Line
if ($versionLine -cnotmatch '^version: (([0-9]+)\.([0-9]+)\.([0-9]+)-(alpha|beta)\.[1-9][0-9]*)\+([1-9][0-9]*)$') {
  throw 'Expected a numbered alpha or beta build.'
}
$version = $Matches[1]
$channel = $Matches[5]
$build = [int]$Matches[6]
$exe = (Get-Item -LiteralPath "$Payload/cedarflake_shizuku.exe").VersionInfo
if ("$($exe.FileMajorPart).$($exe.FileMinorPart).$($exe.FileBuildPart).$($exe.FilePrivatePart)" -cne
    "$($Matches[2]).$($Matches[3]).$($Matches[4]).$build") { throw 'Rebuild the correct Windows version first.' }
$sha = git -C $root rev-parse HEAD
$dirty = [bool](git -C $root status --porcelain --untracked-files=normal)
if ($env:GITHUB_ACTIONS -eq 'true' -and ($dirty -or $env:GITHUB_SHA -cne $sha)) {
  throw 'Quality must package its clean checkout.'
}
$distribution = Join-Path $out 'windows-public'
$preview = Join-Path $out 'windows-test'
$work = Join-Path $buildRoot "package-work/$([guid]::NewGuid().ToString('N'))"
$installers = Join-Path $work 'installers'
foreach ($folder in $distribution, $preview, $installers) {
  if (Test-Path -LiteralPath $folder) { throw "A fresh directory is required: $folder" }
  [void][IO.Directory]::CreateDirectory($folder)
}
$stampPath = Join-Path $Payload 'data/shizuku-build.json'
if (Test-Path -LiteralPath $stampPath) { throw 'Payload already has a build identity.' }
$files = foreach ($f in Get-ChildItem -LiteralPath $Payload -File -Recurse -Force) {
  if ($f.LinkType) { throw 'Linked artifact in payload.' }
  $relative = [IO.Path]::GetRelativePath($Payload, $f.FullName).Replace('\','/')
  "$((Get-FileHash -LiteralPath $f.FullName).Hash)  $relative"
}
[string[]]$inventory = $files
[Array]::Sort($inventory, [StringComparer]::Ordinal)
$payloadHash = [Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes(($inventory -join [char]10)))
$identity = [ordered]@{
  schema = 1; repository = 'Cedarflake/Cedarflake-Shizuku'; tag = "v$version"
  version = $version; build = $build; channel = $channel; architecture = 'x64'
  commit = $sha; run_id = [long]$env:GITHUB_RUN_ID; run_attempt = [int]$env:GITHUB_RUN_ATTEMPT
  local_changes = $dirty; payload_sha256 = [Convert]::ToHexString($payloadHash).ToLowerInvariant()
}
$stamp = $identity + @{distribution = 'portable'}
$stamp | ConvertTo-Json | Set-Content -LiteralPath $stampPath -Encoding utf8
try {
  $packages = New-ShizukuInstallers -Payload $Payload -OutputDirectory $installers -Version $version -Build $build -AcceptWixBinaryEula:$AcceptWixBinaryEula
  $portable = New-ShizukuPortable -Payload $Payload -Version $version -OutputDirectory $distribution -Work $work
  $update = $identity + [ordered]@{
    installed = (Get-ShizukuAsset $packages.MsiPath) + @{ product_code = $packages.ProductCode; upgrade_code = $packages.UpgradeCode; product_version = $packages.MsiVersion }
    archive = Get-ShizukuAsset $portable.Archive
    portable = (Get-ShizukuAsset $portable.Package) + @{ engine_sha256 = $script:EngineDigest }
  }
  $test = $identity + @{msix = (Get-ShizukuAsset $packages.MsixPath) + @{
    name = $packages.MsixName; publisher = $packages.MsixPublisher; package_version = $packages.MsixVersion; signed = $false
  }}
  Copy-Item -LiteralPath $packages.MsiPath -Destination $distribution
  Copy-Item -LiteralPath $packages.MsixPath -Destination $preview
  $update | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath "$distribution/shizuku-update-windows-x64.json" -Encoding utf8
  $test | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath "$preview/shizuku-msix-test-windows-x64.json" -Encoding utf8
  Get-ShizukuWindowsFiles @($distribution, $preview) $version $build $sha $identity.run_id
} finally {
  Assert-ShizukuInstallerPath $work $buildRoot
  if (!(Get-ChildItem -LiteralPath $work -Attributes ReparsePoint -Recurse -Force)) {
    Remove-Item -LiteralPath $work -Recurse -Force
  }
}
