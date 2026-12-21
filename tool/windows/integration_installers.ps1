#requires -Version 5.1
[CmdletBinding(DefaultParameterSetName='Both')]
param(
  [Parameter(Mandatory)][string]$Baseline,
  [Parameter(Mandatory)][string]$Candidate,
  [Parameter(Mandatory)][string]$Results,
  [Parameter(ParameterSetName='Msi')][switch]$MsiOnly,
  [Parameter(ParameterSetName='Msix')][switch]$MsixOnly,
  [switch]$Launch
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$user = [Security.Principal.WindowsIdentity]::GetCurrent()
$admin = [Security.Principal.WindowsPrincipal]::new($user)
$hosted = $env:GITHUB_ACTIONS -ceq 'true' -and $env:RUNNER_ENVIRONMENT -ceq 'github-hosted'
if (($user.Name.Split('\')[-1] -cne 'WDAGUtilityAccount' -and !$hosted) -or
    !$admin.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator) -or
    $env:PROCESSOR_ARCHITECTURE -cne 'AMD64') {
  throw 'Run only in an elevated x64 Windows Sandbox guest or a disposable GitHub-hosted Windows runner.'
}

$Results = [IO.Path]::GetFullPath($Results)
[void][IO.Directory]::CreateDirectory($Results)
$resultPath = Join-Path $Results 'result.json'
if (Test-Path -LiteralPath $resultPath) { throw 'Use a fresh results directory.' }
$result = [ordered]@{
  status = 'failed'
  msi = if ($MsixOnly) { 'skipped' } else { 'pending' }
  msix = if ($MsiOnly) { 'skipped' } else { 'pending' }
  launch = [bool]$Launch
  phase = 'preflight'
  error = $null
}
$folder = Join-Path $env:ProgramFiles 'Cedarflake Shizuku'
$registration = 'HKLM:\SOFTWARE\Cedarflake\Shizuku\Installer'
$uninstall = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall'
$programs = [Environment]::GetFolderPath('CommonPrograms')
$shortcut = Join-Path $programs 'Shizuku.lnk'
$packageName = 'Cedarflake.Shizuku.Preview'
$catalog = Join-Path $env:APPDATA 'dev.cedarflake\cedarflake_shizuku\Shizuku'
$preferences = 'HKCU:\Software\NativeAPI\Preferences\Cedarflake.Shizuku'
$behavior = '{"close":"exit"}'
$databasePath = Join-Path $catalog 'library.sqlite'
$marker = Join-Path $catalog 'installer-test.txt'
$media = Join-Path $env:USERPROFILE 'Music\shizuku-installer-test.m3u8'
$token = [guid]::NewGuid().ToString()

function Set-Phase([string]$Name) {
  $result.phase = $Name
  Add-Content -LiteralPath (Join-Path $Results 'progress.txt') -Value $Name -Encoding UTF8
  Write-Host $Name
}

function Read-InstallerPair([string]$Directory) {
  $msi = @(Get-ChildItem -LiteralPath $Directory -File -Filter 'Cedarflake-Shizuku-v*-windows-x64.msi')
  if ($msi.Count -ne 1) { throw "Expected one Shizuku MSI in $Directory." }
  $file = $msi[0]
  $msix = Join-Path $file.DirectoryName ($file.BaseName + '-unsigned.msix')
  $installer = New-Object -ComObject WindowsInstaller.Installer
  $database = $installer.OpenDatabase($file.FullName, 0)
  $view = $database.OpenView('SELECT * FROM Property')
  $properties = @{}
  try {
    [void]$view.Execute()
    while ($row = $view.Fetch()) { $properties[$row.StringData(1)] = $row.StringData(2) }
  } finally {
    [void]$view.Close()
    foreach ($object in $view, $database, $installer) {
      [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($object)
    }
  }
  if ($properties.ProductName -cne 'Cedarflake Shizuku' -or
      $properties.UpgradeCode -cne '{22A53233-99C6-4A97-B3E2-CDCC6D7197D5}' -or
      $properties.ProductCode -cnotmatch '^\{6EAB6CF3-3FC9-4192-AD88-BB31[0-9A-F]{8}\}$') {
    throw 'Unexpected MSI identity.'
  }
  $archive = [IO.Compression.ZipFile]::OpenRead($msix)
  try {
    $reader = [IO.StreamReader]::new($archive.GetEntry('AppxManifest.xml').Open())
    try { $manifest = [xml]$reader.ReadToEnd() } finally { $reader.Dispose() }
    $identity = $manifest.Package.Identity
    if ($archive.GetEntry('AppxSignature.p7x') -or $identity.Name -cne $packageName -or
        $identity.Publisher -cne 'CN=Cedarflake, OID.2.25.311729368913984317654407730594956997722=1' -or
        $identity.Version -cne "$($properties.ProductVersion).0") {
      throw 'Unexpected MSIX test identity or version.'
    }
    $stream = $archive.GetEntry('cedarflake_shizuku.exe').Open()
    try { $hash = (Get-FileHash -InputStream $stream -Algorithm SHA256).Hash } finally { $stream.Dispose() }
  } finally { $archive.Dispose() }
  return [pscustomobject]@{
    Msi = $file.FullName
    Msix = $msix
    Code = $properties.ProductCode
    Version = [version]$properties.ProductVersion
    Tag = $file.BaseName -creplace '^Cedarflake-Shizuku-v|-windows-x64$', ''
    ExeHash = $hash
  }
}

function Assert-UserData {
  if ([IO.File]::ReadAllText($marker) -cne $token -or [IO.File]::ReadAllText($media) -cne $token -or
      (Get-ItemProperty -LiteralPath $preferences).windowsBehavior -cne $behavior) {
    throw 'The test catalog marker, original playlist or saved preference changed.'
  }
}

function Assert-Application($Pair, [string]$Path, [string]$Channel) {
  $stamp = Get-Content -LiteralPath (Join-Path $Path 'data/shizuku-build.json') -Raw -Encoding UTF8 | ConvertFrom-Json
  $exe = Join-Path $Path 'cedarflake_shizuku.exe'
  if ($stamp.version -cne $Pair.Tag -or $stamp.build -ne $Pair.Version.Build -or
      $stamp.distribution -cne $Channel -or (Get-FileHash -LiteralPath $exe).Hash -cne $Pair.ExeHash) {
    throw "Installed $Channel build or executable does not match $($Pair.Tag)."
  }
  Assert-UserData
}

function Test-PlayerLaunch([string]$Directory, [switch]$WaitForCatalog) {
  $exe = Join-Path $Directory 'cedarflake_shizuku.exe'
  $app = Start-Process -FilePath $exe -WorkingDirectory $Directory -WindowStyle Hidden -PassThru
  try {
    [void]$app.Handle
    $timer = [Diagnostics.Stopwatch]::StartNew()
    do {
      if ($app.WaitForExit(200)) { throw "Player exited during startup ($($app.ExitCode))." }
      $app.Refresh()
      if ($timer.Elapsed.TotalSeconds -gt 60) {
        $loaded = @($app.Modules | Where-Object { $_.ModuleName -match '^(flutter_windows|msvcp140|vcruntime140(_1)?|cnativeapi)\.dll$' })
        throw "Window did not appear. Title '$($app.MainWindowTitle)', loaded modules: $($loaded.ModuleName -join ', ')."
      }
    } until ($app.MainWindowHandle -ne 0 -and $app.MainWindowTitle -ceq 'Shizuku' -and
        (!$WaitForCatalog -or [IO.File]::Exists($databasePath)))
    if (!$app.CloseMainWindow() -or !$app.WaitForExit(30000) -or $app.ExitCode -ne 0) {
      throw 'Shizuku did not close normally.'
    }
  } finally {
    if (!$app.HasExited) { $app.Kill(); [void]$app.WaitForExit(10000) }
    $app.Dispose()
  }
}

function Invoke-MsiCheck([string]$Phase, $Pair, [string]$Action = '/i') {
  Set-Phase "msi-$Phase"
  $log = Join-Path $Results "$Phase.log"
  $target = if ($Action -eq '/x') { $Pair.Code } else { $Pair.Msi }
  $arguments = @($Action, ('"{0}"' -f $target), '/qn', '/norestart', '/l*v', ('"{0}"' -f $log))
  $child = Start-Process -FilePath "$env:SystemRoot\System32\msiexec.exe" -ArgumentList $arguments `
    -WindowStyle Hidden -PassThru
  try {
    [void]$child.Handle
    if (!$child.WaitForExit(420000)) { throw 'Windows Installer timed out.' }
    if ($Phase -ceq 'downgrade') {
      if ($child.ExitCode -ne 1603 -or !(Select-String -LiteralPath $log -SimpleMatch -Quiet `
          -Pattern "WIX_DOWNGRADE_DETECTED = $($current.Code)")) {
        throw 'MSI did not reject the older version as a downgrade.'
      }
    } elseif ($child.ExitCode -ne 0) { throw "Windows Installer exited with $($child.ExitCode)." }
  } finally { $child.Dispose() }
}

function Assert-MsiRemoved {
  foreach ($path in $folder, $shortcut, $registration, "$uninstall\$($current.Code)", "$uninstall\$($old.Code)") {
    if (Test-Path -LiteralPath $path) { throw "Unexpected Shizuku installation: $path." }
  }
}

function Assert-MsiInstalled($Pair) {
  $arp = Get-ItemProperty -LiteralPath "$uninstall\$($Pair.Code)"
  $path = (Get-ItemProperty -LiteralPath $registration).InstallFolder
  $shell = New-Object -ComObject Shell.Application
  try {
    $link = $shell.NameSpace($programs).ParseName('Shizuku.lnk')
    $id = $link.ExtendedProperty('System.AppUserModel.ID')
  } finally { [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($shell) }
  if ($path.TrimEnd('\') -ine $folder -or $arp.DisplayVersion -cne $Pair.Version.ToString() -or
      $arp.InstallLocation.TrimEnd('\') -ine $folder -or $id -cne 'mpv_audio_kit.Shizuku') {
    throw 'Unexpected MSI registration, installation path or shortcut identity.'
  }
  Assert-Application $Pair $folder 'installed'
}

function Get-InstalledPreview($Pair) {
  $packages = @(Get-AppxPackage -Name $packageName)
  if ($packages.Count -ne 1 -or $packages[0].Version.ToString() -cne "$($Pair.Version).0" -or
      $packages[0].Architecture.ToString() -ine 'X64') { throw 'Unexpected MSIX registration.' }
  Assert-Application $Pair $packages[0].InstallLocation 'msix'
  return $packages[0]
}

function Assert-PreviewRemoved {
  if (Get-AppxPackage -Name $packageName -AllUsers) { throw 'The preview MSIX is already registered.' }
}

try {
  Add-Type -AssemblyName System.IO.Compression.FileSystem
  $old = Read-InstallerPair $Baseline
  $current = Read-InstallerPair $Candidate
  if ($old.Version -ge $current.Version -or $old.Code -ceq $current.Code) { throw 'Expected a newer MSI product.' }
  Assert-MsiRemoved
  if ($env:SHIZUKU_DATA_DIRECTORY -or (Test-Path -LiteralPath $catalog) -or
      (Test-Path -LiteralPath $media) -or (Test-Path -LiteralPath $preferences) -or
      (Get-Process -Name 'cedarflake_shizuku' -ErrorAction SilentlyContinue)) {
    throw 'Use a clean user profile without an existing Shizuku session.'
  }
  # Exercise the actual preference and data locations in the disposable profile.
  [void][IO.Directory]::CreateDirectory($catalog)
  [void][IO.Directory]::CreateDirectory((Split-Path -Parent $media))
  [IO.File]::WriteAllText($marker, $token)
  [IO.File]::WriteAllText($media, $token)
  [void](New-Item -Path $preferences -Force)
  [void](New-ItemProperty -LiteralPath $preferences -Name windowsBehavior -Value $behavior -PropertyType String)

  if (!$MsixOnly) {
    $result.msi = 'failed'
    Invoke-MsiCheck 'clean' $current
    Assert-MsiInstalled $current
    Invoke-MsiCheck 'clean-remove' $current '/x'
    Assert-MsiRemoved
    Assert-UserData
    Invoke-MsiCheck 'baseline' $old
    Assert-MsiInstalled $old
    if ($Launch) {
      Set-Phase 'msi-baseline-launch'
      Test-PlayerLaunch $folder -WaitForCatalog
      if ((Get-Item -LiteralPath $databasePath).Length -eq 0) { throw 'Baseline catalog was empty.' }
      $result.baselineCatalog = (Get-FileHash -LiteralPath $databasePath).Hash
    }
    Invoke-MsiCheck 'upgrade' $current
    if (Test-Path -LiteralPath "$uninstall\$($old.Code)") { throw 'Old MSI product remained registered.' }
    Assert-MsiInstalled $current
    if ($Launch) {
      if ((Get-FileHash -LiteralPath $databasePath).Hash -cne $result.baselineCatalog) { throw 'MSI upgrade changed the catalog.' }
      Set-Phase 'msi-launch'
      Test-PlayerLaunch $folder
      $result.upgradedCatalog = (Get-FileHash -LiteralPath $databasePath).Hash
    }
    Invoke-MsiCheck 'downgrade' $old
    Assert-MsiInstalled $current
    Invoke-MsiCheck 'remove' $current '/x'
    Assert-MsiRemoved
    Assert-UserData
    if ($Launch -and (Get-FileHash -LiteralPath $databasePath).Hash -cne $result.upgradedCatalog) {
      throw 'MSI downgrade attempt or removal changed the catalog.'
    }
    $result.msi = 'passed'
  }

  if (!$MsiOnly) {
    $result.msix = 'failed'
    Set-Phase 'msix-clean'
    if ($PSVersionTable.PSEdition -eq 'Core') { Import-Module Appx -UseWindowsPowerShell }
    Assert-PreviewRemoved
    Add-AppxPackage -Path $current.Msix -AllowUnsigned
    $clean = Get-InstalledPreview $current
    Set-Phase 'msix-clean-remove'
    Remove-AppxPackage -Package $clean.PackageFullName -AllUsers
    Assert-PreviewRemoved
    Assert-UserData
    Set-Phase 'msix-baseline'
    Add-AppxPackage -Path $old.Msix -AllowUnsigned
    $previous = Get-InstalledPreview $old
    Set-Phase 'msix-upgrade'
    Add-AppxPackage -Path $current.Msix -AllowUnsigned
    $upgraded = Get-InstalledPreview $current
    if ($previous.PackageFamilyName -cne $upgraded.PackageFamilyName) { throw 'MSIX family changed.' }
    if ($Launch) {
      Set-Phase 'msix-launch'
      Test-PlayerLaunch $upgraded.InstallLocation
    }
    Set-Phase 'msix-downgrade'
    try {
      Add-AppxPackage -Path $old.Msix -AllowUnsigned
      throw 'MSIX accepted the older version.'
    } catch {
      if ($_.Exception.ToString() -notmatch '80073D06' -and $_.Exception.HResult -ne 0x80073D06) { throw }
    }
    $remaining = Get-InstalledPreview $current
    Set-Phase 'msix-remove'
    Remove-AppxPackage -Package $remaining.PackageFullName -AllUsers
    Assert-PreviewRemoved
    Assert-UserData
    $result.msix = 'passed'
  }
  Set-Phase 'complete'
  $result.status = 'passed'
} catch {
  $result.error = "$($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))"
  throw
} finally {
  [IO.File]::WriteAllText("$resultPath.tmp", ($result | ConvertTo-Json))
  [IO.File]::Move("$resultPath.tmp", $resultPath)
}
