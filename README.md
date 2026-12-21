![Cedarflake Shizuku](docs/images/shizuku.png)

Shizuku is a local music player for Windows, Linux and macOS. Its progress bar
moves with the music. A drum hit can give the wave a sharp push, while a sustained
note lets it stretch out. The player takes its colors from the album cover and
keeps the current lyric in focus.

![Shizuku showing Home, Now Playing with synced lyrics, the album library, the play queue, a playlist and the equalizer](docs/images/shizuku-showcase.webp)

## Download

**[Shizuku 0.1.0 Alpha 1](https://github.com/Cedarflake/Cedarflake-Shizuku/releases/tag/v0.1.0-alpha.1)** ·
[Release notes](docs/releases/v0.1.0-alpha.1.md) ·
[SHA-256 checksums](https://github.com/Cedarflake/Cedarflake-Shizuku/releases/download/v0.1.0-alpha.1/SHA256SUMS.txt)

| Platform | Package | Getting started |
| --- | --- | --- |
| Windows x64 | [ZIP](https://github.com/Cedarflake/Cedarflake-Shizuku/releases/download/v0.1.0-alpha.1/Cedarflake-Shizuku-v0.1.0-alpha.1-windows-x64.zip) | Extract the entire folder and run `cedarflake_shizuku.exe`. |
| Ubuntu 24.04 x64 | [DEB](https://github.com/Cedarflake/Cedarflake-Shizuku/releases/download/v0.1.0-alpha.1/Cedarflake-Shizuku-v0.1.0-alpha.1-linux-x64.deb) | Open the package with your software installer, then launch Shizuku. |
| macOS on Apple silicon | [DMG](https://github.com/Cedarflake/Cedarflake-Shizuku/releases/download/v0.1.0-alpha.1/Cedarflake-Shizuku-v0.1.0-alpha.1-macos-arm64.dmg) | Open the disk image and drag Shizuku to Applications. |

The interface is in Simplified Chinese. This first preview has no automatic
updates. Windows may warn about an unknown publisher. The Mac app is not
notarized and macOS may block it. Tests on Linux and macOS used a silent audio
output. Physical devices and clean installs still need testing.

## Listening with Shizuku

- **Bring your own music.** Choose **导入文件夹** to add a folder. Browse songs,
  albums, artists, genres or folders. Search the whole library or narrow it to
  the album, artist or folder you have open.
- **Pick up where you left off.** Reopen Shizuku with the queue and position
  restored, paused. Opening a single file from your desktop leaves your saved
  session intact.
- **Shape the queue.** Play a list from any song, add tracks next or at the
  end, or save the queue as a playlist. Like songs, save albums and exchange
  playlists in M3U or M3U8 format.
- **Follow a line.** Open Now Playing for synced lyrics. Select a line to play
  from it, adjust the lyric offset, or calibrate the wave for a Bluetooth headset.
  Switch to the mini player to keep the wave in view.
- **Adjust the sound.** Change playback speed with pitch control, choose an
  output, tune the ten-band equalizer or set a crossfade between tracks.

The [personal library guide](docs/product/personal-library.md) covers playlist
exchange and editing MP3 and FLAC tags. Saving tag edits changes the original
files. Keep a backup before trying batch edits in the alpha.

<sub>The screenshots use a sample library with simulated playback and
[Open Access artwork from The Metropolitan Museum of Art](https://www.metmuseum.org/policies/frequently-asked-questions-image-and-data-resources).
The sample library is not included in the downloads.</sub>

## Development

Use Flutter **3.50.3 stable** and its bundled Dart **3.14.3**. CI reads the Flutter version
from [`.fvmrc`](.fvmrc). With FVM, use `fvm flutter` and `fvm dart`. Otherwise, select this
SDK's `bin` directory in your terminal and editor. Check `flutter --version` before running
the commands below. The [Windows SDK decision](docs/architecture/0002-windows-foundation.md)
records the ANGLE/D3D11 fix. Windows builds require Visual Studio with Desktop development
with C++. See the [verification workflow](docs/development/verification.md).

Run the following commands serially from the repository root in an interactive Windows
desktop session. The integration suite opens temporary windows and exercises the tray, global
shortcuts and system media controls. Playback needs an available audio output even at zero volume.

```powershell
flutter pub get --enforce-lockfile
flutter gen-l10n
dart format --output=none --set-exit-if-changed lib test integration_test
flutter analyze
flutter test test third_party/mpv_audio_kit/test
$previousDataDirectory = $env:SHIZUKU_DATA_DIRECTORY
try {
  $env:SHIZUKU_DATA_DIRECTORY = Join-Path $env:TEMP ("shizuku-tests-" + [guid]::NewGuid())
  flutter test integration_test -d windows --no-pub
} finally {
  $env:SHIZUKU_DATA_DIRECTORY = $previousDataDirectory
}
flutter build windows --release
flutter run -d windows
```

The first test command includes the patched player's spectrum and disposal checks. The second
discovers all Windows workflows, including desktop and playback recovery. For a focused check,
pass one suite path in place of its directory. Hosted CI runs the Windows suites with mpv's
timed null output and leaves the tray workflow to the interactive desktop run.
See [test ownership](docs/development/repository-layout.md#test-ownership-and-naming)
and the [verification workflow](docs/development/verification.md).

The personal library check writes tags only to disposable fixture copies. Windows playback tests
use redistributable fixtures at zero application volume and leave system volume and output settings
untouched. The playback build hook downloads a pinned libmpv binary and checks its SHA-256, so the
first build requires access to the upstream GitHub release.

Application text is generated from `lib/l10n/app_zh.arb`. Generated localization files are not
edited manually. UI/package choices are recorded in
[ADR 0002](docs/architecture/0002-windows-foundation.md).

### Linux and macOS previews

R9 targets Ubuntu 24.04 x64 and Apple silicon Macs for the first desktop checks.
Use the same Flutter version and lockfile on each host. Follow the Flutter
[Linux](https://docs.flutter.dev/platform-integration/linux/setup) or
[macOS](https://docs.flutter.dev/platform-integration/macos/setup) setup guide.
Linux also needs the GTK 3, X11 and Xi development packages. macOS requires Xcode.
The first build downloads the pinned mpv and BPM libraries.

Run `flutter pub get --enforce-lockfile`, then `flutter gen-l10n`. Start the
app with `flutter run -d linux` or `flutter run -d macos`. Select music folders
through the app so macOS can restore the user's access on the next launch.

See [packaging and publishing an alpha](docs/development/verification.md#alpha-releases)
and the [qualification plan](docs/plans/r9-reliability-and-release.md) for the
remaining device and installation checks.

## Product and implementation contracts

- [Product scope](docs/product/overview.md)
- [Layout and interaction](docs/product/interaction.md)
- [Application boundaries](docs/architecture/0001-flutter-application-boundaries.md)
- [Per-stage implementation and acceptance](docs/development/verification.md#stage-implementation-plan)

Local music, extracted artwork and development tools are excluded from source and release packages.

For an isolated acceptance catalog, set `SHIZUKU_DATA_DIRECTORY` for the application process to an
empty scratch directory. Normal startup uses the platform application-support directory. Do not
point this setting at a source music folder. Synthetic test audio lives under `test/fixtures`.

## Third-party software

Shizuku uses [libmpv](third_party/mpv_audio_kit/LICENSES.md) under the LGPL
version 3 or later. The release includes the matching source and build scripts
as a separate download. [BASS and BASS FX](third_party/bass_bpm/UPSTREAM.md)
provide tempo detection under their respective terms. This is a non-commercial
release. See **设置 → 开源许可** for component credits.

## Development blog

- [如果让进度条跟着音乐动起来呢？](docs/blog/shizuku-wave/README.md)
