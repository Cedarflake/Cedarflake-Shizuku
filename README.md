![Cedarflake Shizuku](docs/images/shizuku.png)

A local music player for Windows, Linux and macOS built with Flutter and Dart. Shizuku follows changes in
registered folders and brings playlists, liked songs and saved albums into one catalog.
Home shows recent listening and additions. A normal launch restores the queue and position
paused. Opening a file from the desktop leaves the saved listening session intact.

The [personal library](docs/product/personal-library.md) covers selection, M3U/M3U8 exchange
and explicit tag edits for supported MP3 and FLAC files. See the [roadmap](docs/roadmap.md)
for delivery status and [ADR 0004](docs/architecture/0004-basic-playback.md) for playback
ownership and native dependencies.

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

For an internal candidate, run `flutter build linux --release` or
`flutter build macos --release` on the matching host. Then run
`bash tool/desktop_candidate.sh` to assemble a DEB or DMG under
`build/candidates`. The script does not install, notarize or publish the app.
See the [qualification plan](docs/plans/r9-reliability-and-release.md)
for the remaining device and distribution checks.

## Product and implementation contracts

- [Product scope](docs/product/overview.md)
- [Layout and interaction](docs/product/interaction.md)
- [Application boundaries](docs/architecture/0001-flutter-application-boundaries.md)
- [Per-stage implementation and acceptance](docs/development/verification.md#stage-implementation-plan)

Local music, extracted artwork and development tools are excluded from source and release packages.

For an isolated acceptance catalog, set `SHIZUKU_DATA_DIRECTORY` for the application process to an
empty scratch directory. Normal startup uses the platform application-support directory. Do not
point this setting at a source music folder. Synthetic test audio lives under `test/fixtures`.

## Development blog

- [如果让进度条跟着音乐动起来呢？](docs/blog/shizuku-wave/README.md)
