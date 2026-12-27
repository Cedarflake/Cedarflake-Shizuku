#requires -Version 7.3
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'quality_scope.ps1')

function Assert-Checks([string[]]$Paths, [string]$Windows, [string]$Desktop = '', [string]$Integration = 'skip') {
    if ($Windows -eq 'full') { $Integration = 'hosted' }
    $scope = Get-ShizukuQualityScope $Paths
    if ($scope.Windows -cne $Windows -or $scope.Integration -cne $Integration -or
        ($scope.Desktop -join ',') -cne $Desktop) {
        throw "Unexpected checks for [$Paths]: $($scope | ConvertTo-Json -Compress)"
    }
    if ($Windows -eq 'full' -and ($scope.Tests -join ',') -cne 'test,third_party/mpv_audio_kit/test') {
        throw 'Full Windows checks must include the patched player'
    }
}

Push-Location (Join-Path $PSScriptRoot '..')
try {
    Assert-Checks @() full 'linux,macos'
    $missing = @(Get-ShizukuChangedPaths ('f' * 40))
    if ($missing.Count -or $LASTEXITCODE) { throw 'Missing history must allow full verification' }
    Assert-Checks @('.github/workflows/quality.yml') full 'linux,macos'
    Assert-Checks @('.fvmrc') full 'linux,macos'
    Assert-Checks @('README.ja.md', 'docs/images/wave.gif', 'EULA.md', 'SECURITY.md', 'LICENSE') skip
    Assert-Checks @('docs/releases/v1.0.0.md', 'pubspec.yaml') full 'linux,macos'
    Assert-Checks @('windows/runner/main.cpp', 'README.md') full
    Assert-Checks @('third_party/mpv_audio_kit/windows/plugin.cpp') full
    Assert-Checks @('linux/runner/main.cc', 'third_party/mpv_audio_kit/linux/plugin.cc') skip linux
    Assert-Checks @('macos/Runner/App.swift', 'third_party/mpv_audio_kit/darwin/Package.swift') skip macos
    Assert-Checks @('lib/l10n/app_ja.arb', 'native/posix_file.c') full 'linux,macos'
    Assert-Checks @('lib/app/presentation/shell.dart', 'linux/app.cc') tests linux accessibility
    Assert-Checks @('lib/l10n/app_en.arb') tests -Integration accessibility
    Assert-Checks @('lib/features/library/presentation/widgets/collection_tile.dart') tests -Integration accessibility
    Assert-Checks @('lib/l10n/app_en.arb', 'windows/app.cpp') full
    Assert-Checks @('test/support/shared.dart') tests
    Assert-Checks @('lib/audio/reader.dart', 'docs/reader.md') full 'linux,macos'
    Assert-Checks @('unclassified/file.md') full 'linux,macos'

    $test = git ls-files -- 'test/audio/*_test.dart' | Select-Object -First 1
    if (!$test -or ((Get-ShizukuQualityScope @($test)).Tests -join ',') -cne $test) {
        throw 'A single changed suite must run on its own'
    }
    $mixed = Get-ShizukuQualityScope @($test, 'lib/features/playback/presentation/pages/mini_player.dart')
    if ($mixed.Integration -cne 'accessibility' -or $mixed.Tests -cnotcontains $test -or $mixed.Tests -cnotcontains 'test/app' -or
        $mixed.Tests -cnotcontains 'test/architecture' -or
        $mixed.Tests -cnotcontains 'test/features/playback/presentation') {
        throw 'Presentation checks must keep additional changed suites'
    }
} finally {
    Pop-Location
}
