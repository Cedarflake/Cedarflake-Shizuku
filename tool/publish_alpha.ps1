#requires -Version 7.3
[CmdletBinding()]
param([switch]$Publish)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
$repo = 'Cedarflake/Cedarflake-Shizuku'
Push-Location (Join-Path $PSScriptRoot '..')
try {
  if ((git branch --show-current) -ne 'main' -or (git status --porcelain)) {
    throw 'Run from a clean main checkout.'
  }
  $sha = git rev-parse HEAD
  $main = gh api "repos/$repo/commits/main" --jq .sha
  if ($main -ne $sha) { throw 'Local main differs from GitHub.' }
  $version = (Select-String -Path pubspec.yaml -Pattern '^version: (.+)$').Matches[0].Groups[1].Value
  if ($version -notmatch '^([0-9]+\.[0-9]+\.[0-9]+-alpha\.[0-9]+)\+[0-9]+$') {
    throw 'Expected an alpha version with a build number.'
  }
  $tag = "v$($Matches[1])"
  $notes = "docs/releases/$tag.md"
  if (!(Test-Path -LiteralPath $notes -PathType Leaf)) { throw "Missing $notes" }
  $run = gh run list -R $repo --workflow quality.yml --branch main --commit $sha `
    --status success --limit 1 --json databaseId --jq '.[0].databaseId // empty'
  if (!$run) { throw 'No successful Quality run for this commit.' }

  $dir = Join-Path $PWD.Path "build/releases/$tag-$run-$([guid]::NewGuid().ToString('N'))"
  $name = 'libmpv-r29-source.zip'
  $archive = Join-Path $PWD.Path "build/native-sources/$name"
  if (!(Test-Path -LiteralPath $archive)) {
    [void][IO.Directory]::CreateDirectory((Split-Path -Parent $archive))
    gh release download v0.1.0-alpha.1 -R $repo --pattern $name --dir build/native-sources
  }
  if ((Get-FileHash -LiteralPath $archive).Hash -ne '637EEEC8C34A4E9F37AF4A1F62ED04E5A2309127DBB8CFFAA48EE44933341E62') {
    throw 'The source archive does not match libmpv r29.'
  }
  gh run download $run -R $repo --pattern 'shizuku-*' --dir $dir
  $assets = foreach ($target in 'windows-x64.zip', 'linux-x64.deb', 'macos-arm64.dmg') {
    $platform = $target.Split('-')[0]
    $file = "Cedarflake-Shizuku-$tag-$target"
    $out = Join-Path $dir "shizuku-$platform"
    $package = @(Get-ChildItem -LiteralPath $out -Recurse -File)
    if ($package.Count -ne 1 -or $package[0].Name -cne $file -or !$package[0].Length) {
      throw "Expected a single $file from Quality."
    }
    $package[0].FullName
  }
  $assets += $archive
  $sums = Join-Path $dir 'SHA256SUMS.txt'
  $lines = foreach ($asset in $assets) {
    "$((Get-FileHash -LiteralPath $asset).Hash.ToLowerInvariant())  $([IO.Path]::GetFileName($asset))"
  }
  [IO.File]::WriteAllText($sums, ($lines -join [char]10) + [char]10)
  Write-Host "$tag from $sha, Quality run $run"
  Write-Host $dir
  $lines
  if ($Publish) {
    if ((gh api "repos/$repo/commits/main" --jq .sha) -ne $sha) { throw 'Main has moved.' }
    if (git ls-remote --tags origin "refs/tags/$tag") { throw "$tag already exists." }
    gh release create $tag @assets $sums -R $repo --target $sha --prerelease `
      --title "Cedarflake Shizuku $tag" --notes-file $notes
  }
} finally {
  Pop-Location
}
