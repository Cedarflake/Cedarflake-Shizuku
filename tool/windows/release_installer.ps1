#requires -Version 7.3

function Assert-ShizukuInstallerPath([string]$Path, [string]$Root) {
  if (!$Path.StartsWith($Root + '\', [StringComparison]::OrdinalIgnoreCase)) {
    throw "Installer output must be under $Root."
  }
  for ($item = $Path; $item; $item = [IO.Path]::GetDirectoryName($item)) {
    if ((Test-Path -LiteralPath $item) -and
        ((Get-Item -LiteralPath $item -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
      throw "Redirected installer path: $item"
    }
    if ($item -eq $Root) { break }
  }
}

function Get-ShizukuWix([string]$BuildRoot, [string]$Work) {
  $name = 'wixtoolset.sdk.7.0.0.nupkg'
  $hash = 'AF8F72FB2550E9C2CF00B6EAF5E3ED811514AA2B3F344DFA342540AF39676979'
  $archive = Join-Path $BuildRoot "toolchains/$name"
  Assert-ShizukuInstallerPath $archive $BuildRoot
  if (!(Test-Path -LiteralPath $archive)) {
    $download = Join-Path $Work $name
    Invoke-WebRequest -Uri "https://api.nuget.org/v3-flatcontainer/wixtoolset.sdk/7.0.0/$name" `
      -OutFile $download -TimeoutSec 180
    if ((Get-FileHash -LiteralPath $download).Hash -cne $hash) { throw 'WiX download differs from its pin.' }
    [void][IO.Directory]::CreateDirectory((Split-Path -Parent $archive))
    [IO.File]::Move($download, $archive)
  }
  if ((Get-FileHash -LiteralPath $archive).Hash -cne $hash) { throw 'WiX SDK differs from its pin.' }
  $sdk = Join-Path $Work 'wix'
  [IO.Compression.ZipFile]::ExtractToDirectory($archive, $sdk)
  return Join-Path $sdk 'tools/net472/x64/wix.exe'
}

function Invoke-ShizukuInstallerTool([string]$Tool, [string[]]$Arguments) {
  $PSNativeCommandUseErrorActionPreference = $false
  $log = & $Tool @Arguments 2>&1
  if ($LASTEXITCODE) { throw "$Tool exited with $LASTEXITCODE. $($log -join [Environment]::NewLine)" }
}

function Assert-ShizukuPayloadFile([string]$Expected, [string]$Extracted) {
  if ((Get-FileHash -LiteralPath $Expected).Hash -cne (Get-FileHash -LiteralPath $Extracted).Hash) {
    throw "Installer changed $Expected."
  }
}

function Test-ShizukuMsi([string]$Wix, [string]$Msi, [string]$Stage, [string]$Work) {
  $extracted = Join-Path $Work 'msi'
  $source = Join-Path $Work 'decompiled.wxs'
  Invoke-ShizukuInstallerTool $Wix @('-acceptEula', 'wix7', 'msi', 'decompile', '-x', $extracted,
    '-out', $source, $Msi)
  $xml = [xml](Get-Content -LiteralPath $source -Raw -Encoding utf8)
  # WiX extracts cabinet entries by file ID. Rebuild target paths from the directory table.
  $files = $xml.GetElementsByTagName('File')
  if ($files.Count -ne @(Get-ChildItem -LiteralPath $Stage -Force -Recurse -File).Count) {
    throw 'Unexpected MSI file count.'
  }
  foreach ($file in $files) {
    $path = $file.Name
    $directory = $file.ParentNode.ParentNode
    while ($directory.Id -cne 'INSTALLFOLDER') {
      if ($directory.LocalName -cne 'Directory') { throw "Unexpected MSI directory for $path." }
      $path = Join-Path $directory.Name $path
      $directory = $directory.ParentNode
    }
    Assert-ShizukuPayloadFile (Join-Path $Stage $path) (Join-Path $extracted "File/$($file.Id)")
  }
}

function Test-ShizukuMsix([string]$MakeAppx, [string]$Msix, [string]$Stage, [string]$Work) {
  $extracted = Join-Path $Work 'msix'
  Invoke-ShizukuInstallerTool $MakeAppx @('unpack', '/no', '/p', $Msix, '/d', $extracted)
  $files = @(Get-ChildItem -LiteralPath $Stage -Force -Recurse -File)
  if (!(Test-Path -LiteralPath (Join-Path $extracted 'AppxBlockMap.xml')) -or
      @(Get-ChildItem -LiteralPath $extracted -Force -Recurse -File).Count -ne $files.Count + 1) {
    throw 'Unexpected unsigned MSIX contents.'
  }
  foreach ($file in $files) {
    $path = [IO.Path]::GetRelativePath($Stage, $file.FullName)
    Assert-ShizukuPayloadFile $file.FullName (Join-Path $extracted $path)
  }
}

function New-ShizukuPackageLogos([string]$Icon, [string]$Directory) {
  Add-Type -AssemblyName System.Drawing
  [void][IO.Directory]::CreateDirectory($Directory)
  $appIcon = [Drawing.Icon]::new($Icon, 256, 256)
  try {
    $image = $appIcon.ToBitmap()
    try {
      $sizes = @{ StoreLogo = 50; Square44x44Logo = 44; Square150x150Logo = 150 }
      foreach ($name in $sizes.Keys) {
        $bitmap = [Drawing.Bitmap]::new($sizes[$name], $sizes[$name])
        try {
          $graphics = [Drawing.Graphics]::FromImage($bitmap)
          try {
            $graphics.InterpolationMode = [Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
            $graphics.DrawImage($image, 0, 0, $bitmap.Width, $bitmap.Height)
            $bitmap.Save((Join-Path $Directory "$name.png"), [Drawing.Imaging.ImageFormat]::Png)
          } finally { $graphics.Dispose() }
        } finally { $bitmap.Dispose() }
      }
    } finally { $image.Dispose() }
  } finally { $appIcon.Dispose() }
}

function New-ShizukuInstallers {
  [CmdletBinding()]
  param(
    [Parameter(Mandatory)][string]$Payload,
    [Parameter(Mandatory)][string]$OutputDirectory,
    [Parameter(Mandatory)][string]$Version,
    [Parameter(Mandatory)][ValidateRange(1, 65535)][int]$Build,
    [switch]$AcceptWixBinaryEula
  )

  $ErrorActionPreference = 'Stop'
  Set-StrictMode -Version Latest
  if (!$AcceptWixBinaryEula) { throw 'Review WiX 7 OSMFEULA.txt and pass -AcceptWixBinaryEula to use its binaries.' }
  if ([Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64' -or !$IsWindows) {
    throw 'Use x64 PowerShell on Windows.'
  }
  if ($Version -cnotmatch '^([0-9]{1,3})\.([0-9]{1,3})\.[0-9]+-(?:alpha|beta)\.[1-9][0-9]*$' -or
      [int]$Matches[1] -gt 255 -or [int]$Matches[2] -gt 255) {
    throw 'Expected an alpha or beta version with MSI-compatible major and minor numbers.'
  }
  $major = [int]$Matches[1]
  $minor = [int]$Matches[2]
  $msiVersion = "$major.$minor.$Build"
  $upgradeCode = '{22A53233-99C6-4A97-B3E2-CDCC6D7197D5}'
  # Encode MSI's 8.8.16-bit version fields so a rebuild keeps the same product code.
  $productCode = '{{6EAB6CF3-3FC9-4192-AD88-BB31{0:X2}{1:X2}{2:X4}}}' -f $major, $minor, $Build

  $repo = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
  $buildRoot = Join-Path $repo 'build'
  $OutputDirectory = [IO.Path]::GetFullPath($OutputDirectory).TrimEnd('\')
  $Payload = [IO.Path]::GetFullPath($Payload).TrimEnd('\')
  Assert-ShizukuInstallerPath $OutputDirectory $buildRoot
  if ($OutputDirectory.StartsWith($Payload + '\', [StringComparison]::OrdinalIgnoreCase) -or
      ((Test-Path -LiteralPath $OutputDirectory) -and (Get-ChildItem -LiteralPath $OutputDirectory -Force))) {
    throw 'Use an empty installer output directory outside the payload.'
  }
  if (!(Test-Path -LiteralPath (Join-Path $Payload 'cedarflake_shizuku.exe') -PathType Leaf) -or
      ((Get-Item -LiteralPath $Payload).Attributes -band [IO.FileAttributes]::ReparsePoint) -or
      (Get-ChildItem -LiteralPath $Payload -Force -Recurse -Attributes ReparsePoint)) {
    throw 'Expected a self-contained Shizuku payload without links.'
  }
  $metadata = 'data/shizuku-build.json'
  $stamp = Get-Content -LiteralPath (Join-Path $Payload $metadata) -Raw -Encoding utf8 | ConvertFrom-Json
  if ($stamp.distribution -cne 'portable' -or $stamp.version -cne $Version -or
      $stamp.build -ne $Build -or $stamp.architecture -cne 'x64') {
    throw 'Portable build metadata does not match the installer request.'
  }
  $kit = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows Kits\Installed Roots' -Name KitsRoot10
  $makeAppx = Join-Path $kit.KitsRoot10 'bin/10.0.26100.0/x64/makeappx.exe'
  if (!(Test-Path -LiteralPath $makeAppx)) { throw 'Windows SDK 10.0.26100.0 with MakeAppx is required.' }

  $name = "Cedarflake-Shizuku-v$Version-windows-x64"
  $work = Join-Path $buildRoot ("installer-" + [guid]::NewGuid().ToString('N'))
  $stage = Join-Path $work 'payload'
  $msi = Join-Path $work "$name.msi"
  $msix = Join-Path $work "$name-unsigned.msix"
  $icon = Join-Path $repo 'windows/runner/resources/app_icon.ico'
  [void][IO.Directory]::CreateDirectory($work)
  try {
    $wix = Get-ShizukuWix $buildRoot $work
    Copy-Item -LiteralPath $Payload -Destination $stage -Recurse -Force
    $stampPath = Join-Path $stage $metadata
    $stamp.distribution = 'installed'
    $stamp | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $stampPath -Encoding utf8
    Invoke-ShizukuInstallerTool $wix @('-acceptEula', 'wix7', 'build', '-arch', 'x64', '-wx', '-ct', '1',
      '-pdbtype', 'none', '-d', "Version=$msiVersion", '-d', "ProductCode=$productCode",
      '-d', "UpgradeCode=$upgradeCode", '-d', "Icon=$icon", '-d', "Payload=$stage",
      '-intermediatefolder', (Join-Path $work 'obj'), '-out', $msi, (Join-Path $repo 'windows/installer/package.wxs'))
    Test-ShizukuMsi $wix $msi $stage $work

    $stamp.distribution = 'msix'
    $stamp | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $stampPath -Encoding utf8
    $template = Join-Path $repo 'windows/installer/AppxManifest.xml'
    $manifest = [xml](Get-Content -LiteralPath $template -Raw -Encoding utf8)
    $identity = $manifest.Package.Identity
    $identity.Version = "$msiVersion.0"
    $manifest.Save((Join-Path $stage 'AppxManifest.xml'))
    New-ShizukuPackageLogos $icon (Join-Path $stage 'Assets')
    Invoke-ShizukuInstallerTool $makeAppx @('pack', '/np', '/no', '/d', $stage, '/p', $msix)
    Test-ShizukuMsix $makeAppx $msix $stage $work

    [void][IO.Directory]::CreateDirectory($OutputDirectory)
    $msiPath = Join-Path $OutputDirectory "$name.msi"
    $msixPath = Join-Path $OutputDirectory "$name-unsigned.msix"
    [IO.File]::Move($msi, $msiPath)
    [IO.File]::Move($msix, $msixPath)
    return [pscustomobject]@{
      MsiPath = $msiPath
      MsixPath = $msixPath
      ProductCode = $productCode
      UpgradeCode = $upgradeCode
      MsiVersion = $msiVersion
      MsixName = $identity.Name
      MsixPublisher = $identity.Publisher
      MsixVersion = $identity.Version
    }
  } finally {
    Assert-ShizukuInstallerPath $work $buildRoot
    if (Get-ChildItem -LiteralPath $work -Force -Recurse -Attributes ReparsePoint) {
      throw "Refusing to remove redirected installer scratch files under $work."
    }
    Remove-Item -LiteralPath $work -Recurse -Force
  }
}
