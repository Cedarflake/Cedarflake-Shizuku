#requires -Version 7.3
[CmdletBinding()]
param([switch]$Publish)

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/windows/release_manifest.ps1"
$PSNativeCommandUseErrorActionPreference = $true
$repo = 'Cedarflake/Cedarflake-Shizuku'
$releases = "repos/$repo/releases"

function Assert-ShizukuMain([string]$Commit) {
  if ((gh api "repos/$repo/commits/main" --jq .sha) -cne $Commit) {
    throw 'main has moved. Start a new Release run from main.'
  }
}

function Get-ShizukuPackages([string]$Commit, [string]$Tag) {
  $quality = gh run list -R $repo --workflow quality.yml --branch main --commit $Commit `
    --json databaseId,status,conclusion,event `
    --jq '[.[] | select(.event == "push" or .event == "workflow_dispatch")][0]' | ConvertFrom-Json
  if (!$quality) { throw 'Run Quality on this main commit first.' }
  $run = $quality.databaseId
  if ($quality.status -ne 'completed') {
    gh run watch $run -R $repo --interval 30 --exit-status | Out-Host
  } elseif ($quality.conclusion -ne 'success') {
    throw "Quality run $run did not pass."
  }

  $available = @(gh api "repos/$repo/actions/runs/$run/artifacts" `
    --jq '.artifacts[] | select(.expired == false) | .name')
  $artifacts = 'shizuku-windows', 'test-msix-windows', 'shizuku-linux', 'shizuku-macos'
  $selection = foreach ($artifact in $artifacts) {
    if ($available -cnotcontains $artifact) {
      throw "Quality run $run has no current $artifact package. Run Quality manually on main at $Commit, then retry Release."
    }
    '--name'
    $artifact
  }

  $dir = Join-Path $PWD.Path "build/releases/$Tag-$run-$([guid]::NewGuid().ToString('N'))"
  $name = 'libmpv-r29-source.zip'
  $archive = Join-Path $PWD.Path "build/native-sources/$name"
  if (!(Test-Path -LiteralPath $archive)) {
    [void][IO.Directory]::CreateDirectory((Split-Path -Parent $archive))
    gh release download v0.1.0-alpha.1 -R $repo --pattern $name --dir build/native-sources | Out-Host
  }
  if ((Get-FileHash -LiteralPath $archive).Hash -ne '637EEEC8C34A4E9F37AF4A1F62ED04E5A2309127DBB8CFFAA48EE44933341E62') {
    throw 'The source archive does not match libmpv r29.'
  }
  gh run download $run -R $repo @selection --dir $dir | Out-Host
  $windows = (Join-Path $dir 'shizuku-windows'), (Join-Path $dir 'test-msix-windows')
  $assets = @(Get-ShizukuWindowsFiles $windows $Tag.Substring(1) $build $Commit $run)
  $assets += foreach ($target in 'linux-x64.deb', 'macos-arm64.dmg') {
    $platform = $target.Split('-')[0]
    $file = "Cedarflake-Shizuku-$Tag-$target"
    $out = Join-Path $dir "shizuku-$platform"
    $package = @(Get-ChildItem -LiteralPath $out -Recurse -File -Force)
    if ($package.Count -ne 1 -or $package[0].Name -cne $file -or
        !$package[0].Length -or $package[0].LinkType) {
      throw "Expected a single $file from Quality."
    }
    $package[0].FullName
  }
  $assets += $archive
  $files = [ordered]@{}
  $lines = foreach ($path in $assets) {
    $filename = Split-Path -Leaf $path
    $files[$filename] = Get-FileHash -LiteralPath $path
    "$($files[$filename].Hash.ToLowerInvariant())  $filename"
  }
  $sums = Join-Path $dir 'SHA256SUMS.txt'
  [IO.File]::WriteAllText($sums, ($lines -join [char]10) + [char]10)
  $files['SHA256SUMS.txt'] = Get-FileHash -LiteralPath $sums
  Write-Host "$Tag from $Commit, Quality run $run"
  Write-Host $dir
  Write-Host ($lines -join [char]10)
  return $files
}

function Find-ShizukuMissingAssets($Release, $Files, $Commit) {
  if (!$Release.draft -or !$Release.prerelease -or $Release.target_commitish -cne $Commit) {
    throw 'Only a draft for this exact prerelease commit can receive packages.'
  }
  foreach ($asset in $Release.assets) {
    if ($asset.name -cnotin $Files.Keys -or $asset.state -ne 'uploaded' -or
        $asset.digest -ne "sha256:$($Files[$asset.name].Hash)") {
      throw "Unexpected or different attachment: $($asset.name)"
    }
  }
  foreach ($name in $Files.Keys) {
    if ($name -cnotin $Release.assets.name) { $Files[$name].Path }
  }
}

Push-Location (Join-Path $PSScriptRoot '..')
try {
  $sha = git rev-parse HEAD
  $onMain = if ($env:GITHUB_ACTIONS -eq 'true') {
    $env:GITHUB_REF -ceq 'refs/heads/main' -and $env:GITHUB_SHA -ceq $sha
  } else {
    (git branch --show-current) -ceq 'main'
  }
  if (!$onMain -or (git status --porcelain)) { throw 'Run from a clean main checkout.' }
  Assert-ShizukuMain $sha
  $version = (Select-String -Path pubspec.yaml -Pattern '^version: (.+)$').Matches[0].Groups[1].Value
  if ($version -cnotmatch '^([0-9]+\.[0-9]+\.[0-9]+-(?:alpha|beta)\.[1-9][0-9]*)\+[0-9]+$') {
    throw 'Expected an alpha or beta version with a build number.'
  }
  $tag = "v$($Matches[1])"
  $build = [int]$version.Split('+')[1]
  $notes = Get-Item -LiteralPath "docs/releases/$tag.md"
  if ($notes.PSIsContainer -or $notes.LinkType -or $notes.Length -gt 64KB) {
    throw 'Expected a release notes file of at most 64 KiB.'
  }
  $body = [Text.UTF8Encoding]::new($false, $true).GetString([IO.File]::ReadAllBytes($notes.FullName))
  if ([string]::IsNullOrWhiteSpace($body)) { throw "Empty release notes for $tag." }

  # Include drafts so an interrupted upload can resume without replacing verified files.
  $release = gh api "${releases}?per_page=100" --paginate `
    --jq ".[] | select(.tag_name == `"$tag`")" | ConvertFrom-Json
  $fields = @('-F', "body=@$($notes.FullName)")
  if ($release -and !$release.draft) {
    if (([string]$release.body).Replace("`r`n", "`n").TrimEnd() -ceq $body.TrimEnd()) {
      Write-Host "$tag release notes are already up to date."
      return
    }
    Write-Host "$tag is published. Only the release notes will change."
    if (!$Publish) { return }
  } else {
    $ref = gh api "repos/$repo/git/matching-refs/tags/$tag" --jq ".[] | select(.ref == `"refs/tags/$tag`")"
    if ($ref) { throw "$tag already exists without a published release." }
    $files = Get-ShizukuPackages $sha $tag
    if (!$Publish) { return }
    Assert-ShizukuMain $sha
    if (!$release) {
      $release = gh api --method POST $releases -f "tag_name=$tag" -f "target_commitish=$sha" `
        -f "name=Cedarflake Shizuku $tag" -F draft=true -F prerelease=true | ConvertFrom-Json
    }
    $missing = @(Find-ShizukuMissingAssets $release $files $sha)
    if ($missing.Count) { gh release upload $tag @missing -R $repo }
    $draft = gh api "$releases/$($release.id)" | ConvertFrom-Json
    if (Find-ShizukuMissingAssets $draft $files $sha) { throw 'Incomplete release attachments.' }
    $fields += '-F', 'draft=false'
  }

  Assert-ShizukuMain $sha
  gh api --method PATCH "$releases/$($release.id)" @fields --jq .html_url
} finally {
  Pop-Location
}
