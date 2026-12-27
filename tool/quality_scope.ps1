#requires -Version 7.3

function Get-ShizukuChangedPaths([string]$Base) {
    if (!$Base -or $Base -cmatch '^0{40}$') { return }
    if ($Base -cnotmatch '^[0-9a-f]{40}$') { throw 'Expected a Git commit ID' }

    # A force push can leave the previous commit outside the fetched history.
    $type = $Base | git cat-file '--batch-check=%(objecttype)'
    if ($LASTEXITCODE) { throw 'Cannot inspect the comparison base' }
    if ($type -cne 'commit') { return }
    git diff --check $Base HEAD -- | Out-Host
    if ($LASTEXITCODE) { throw 'The change contains whitespace errors' }

    # Include both sides of a move, even when a source file becomes a document.
    git diff --name-only --no-renames $Base HEAD --
    if ($LASTEXITCODE) { throw 'Cannot list changed files' }
}

function Get-ShizukuQualityScope([string[]]$Paths) {
    $allTests = @('test', 'third_party/mpv_audio_kit/test')
    $full = [pscustomobject]@{
        Windows = 'full'
        Integration = 'hosted'
        Desktop = @('linux', 'macos')
        Tests = $allTests
    }
    if (!$Paths.Count) { return $full }

    $windows = 'skip'
    $desktop = @()
    $tests = @()
    $presentation = $false
    $sharedTests = $false
    foreach ($path in $Paths) {
        switch -CaseSensitive -Regex ($path) {
            '^(?:AGENTS\.md|README(?:\.[\w-]+)?\.md|LICENSE|EULA\.md|SECURITY\.md|docs/.+\.(?:md|png|webp|gif))$' {}
            '^(?:lib/(?:app|features/[^/]+)/presentation/.+\.dart|lib/l10n/[^/]+\.(?:arb|dart))$' {
                $presentation = $true
            }
            '^(?:test|third_party/mpv_audio_kit/test)/' {
                if ($path -cmatch '^[a-z0-9_/]+_test\.dart$' -and (Test-Path -LiteralPath $path -PathType Leaf)) {
                    $tests += $path
                } else {
                    $sharedTests = $true
                }
            }
            '^(?:third_party/mpv_audio_kit/)?windows/' { $windows = 'full' }
            '^(?:third_party/mpv_audio_kit/)?linux/' { $desktop += 'linux' }
            '^(?:macos|third_party/mpv_audio_kit/darwin)/' { $desktop += 'macos' }
            default { return $full }
        }
    }

    # Fall back to suite roots before a long list can exceed flutter.bat's argument limit.
    if ($sharedTests -or ($tests -join ' ').Length -gt 6000 -or $windows -eq 'full') {
        $tests = $allTests
    } elseif ($presentation) {
        # Feature screens also compose app-level widgets and one another.
        $suites = @('test/app', 'test/architecture') + @(Get-ChildItem -Directory 'test/features/*/presentation' |
            ForEach-Object { "test/features/$($_.Parent.Name)/presentation" })
        $tests = $suites + @($tests | Where-Object { $_ -cnotmatch '^test/(?:app/|architecture/|features/[^/]+/presentation/)' })
    }
    if ($tests.Count -and $windows -eq 'skip') { $windows = 'tests' }
    return [pscustomobject]@{
        Windows = $windows
        Integration = if ($windows -eq 'full') { 'hosted' } elseif ($presentation) { 'accessibility' } else { 'skip' }
        Desktop = @($desktop | Sort-Object -Unique)
        Tests = $tests
    }
}

function Test-ShizukuDocuments([string[]]$Paths) {
    $required = @('LICENSE', 'EULA.md', 'SECURITY.md')
    $utf8 = [Text.UTF8Encoding]::new($false, $true)
    $changed = @($Paths | Where-Object { $_ -cmatch '\.md$' -and (Test-Path -LiteralPath $_) })
    foreach ($path in ($required + $changed | Sort-Object -Unique)) {
        $item = Get-Item -LiteralPath $path -ErrorAction Stop
        if ($item.PSIsContainer -or $item.LinkType) { throw "Expected a document at $path" }
        $body = $utf8.GetString([IO.File]::ReadAllBytes($item.FullName))
        if ([string]::IsNullOrWhiteSpace($body)) { throw "Empty document: $path" }
        if ($path -cmatch '^docs/releases/v.+\.md$' -and $item.Length -gt 64KB) {
            throw "Release notes exceed 64 KiB: $path"
        }
    }
}
