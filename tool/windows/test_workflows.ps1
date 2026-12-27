#requires -Version 7.3
[CmdletBinding()]
param(
    [ValidateSet('accessibility', 'hosted', 'desktop')]
    [string]$Scope = 'accessibility'
)

$ErrorActionPreference = 'Stop'
if (!$IsWindows) { throw 'These integration workflows need Windows' }
$previous = $env:SHIZUKU_DATA_DIRECTORY
Push-Location (Join-Path $PSScriptRoot '../..')
try {
    $env:SHIZUKU_DATA_DIRECTORY = Join-Path $env:TEMP ("shizuku-tests-" + [guid]::NewGuid())
    $probe = 'integration_test/windows_accessibility_test.dart'
    $suites = @($probe)
    if ($Scope -ne 'accessibility') {
        $suites = @(git ls-files -- 'integration_test/*_test.dart')
        if ($LASTEXITCODE -or $suites -cnotcontains $probe) {
            throw 'Windows integration suites must include the accessibility probe'
        }
    }
    if ($Scope -eq 'hosted') {
        # The tray workflow needs an interactive Explorer session.
        $suites = @($suites | Where-Object { $_ -cne 'integration_test/desktop_flow_test.dart' })
        $suites += '--dart-define=SHIZUKU_TEST_NULL_AUDIO=true'
    }

    $command = 'flutter'
    $arguments = @('test', '-d', 'windows', '--no-pub', '-r', 'expanded') + $suites
    if (Get-Command fvm -ErrorAction SilentlyContinue) {
        $command = 'fvm'
        $arguments = @('flutter') + $arguments
    }
    # The engine can report an invalid update without failing the Dart test.
    $rejected = $false
    $walked = $false
    & $command @arguments 2>&1 | ForEach-Object {
        if ("$_" -match 'Failed to update ui::AXTree') { $rejected = $true }
        if ("$_" -match 'Windows accessibility traversal complete') { $walked = $true }
        Write-Host $_
    }
    if ($rejected) { throw 'The Windows accessibility bridge rejected a semantics update' }
    if ($LASTEXITCODE) { throw "Windows integration failed ($LASTEXITCODE)" }
    if (!$walked) { throw 'The native Windows accessibility traversal did not complete' }
} finally {
    $env:SHIZUKU_DATA_DIRECTORY = $previous
    Pop-Location
}
