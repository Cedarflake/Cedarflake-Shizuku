![Cedarflake Shizuku](docs/images/shizuku.png)

A Windows local music player implemented with Flutter and Dart. The
[roadmap](docs/roadmap.md) records delivered stages and remaining work. The current application
includes folder import, a persistent local catalog, recoverable scanning and basic single-track playback.
Track activation starts playback; the persistent bar and Now playing share play/pause, seek,
independent volume, completion and retry state. Navigation preserves playback, and shutdown waits
for the player to release its native resources. Playback choices and the local dependency patch are
recorded in [ADR 0004](docs/architecture/0004-basic-playback.md).

## Development

Use Flutter **3.51.0-1.0.pre-357**, revision `06f1c24345a29b26fc388ca8072f2b03a36a4d82`, and its bundled
Dart SDK. `.fvmrc` records the version; it does not change the SDK selected by a direct `flutter`
command or an absolute executable path. When using FVM, run `fvm flutter` and `fvm dart` instead.
Otherwise, select the pinned SDK's `bin` directory in the terminal and editor. Confirm that
`flutter --version` reports the selected revision before running the commands below. This SDK includes
the Windows ANGLE/D3D11 concurrency fix; Flutter 3.50.0 is not supported. Windows builds require Visual Studio
with Desktop development with C++. See the [verification workflow](docs/development/verification.md).

Run commands serially from the repository root:

```powershell
flutter pub get --enforce-lockfile
flutter gen-l10n
dart format --output=none --set-exit-if-changed lib test integration_test
flutter analyze
flutter test test third_party/mpv_audio_kit/test/player_disposal_test.dart
flutter test integration_test/window_shell_test.dart -d windows
flutter test integration_test/library_flow_test.dart -d windows
flutter test integration_test/playback_flow_test.dart -d windows
flutter build windows --release
flutter run -d windows
```

The unit/widget command includes the patched player's disposal regressions. The Windows playback
integration check uses redistributable fixtures at zero application volume; it does not change the
system volume or output device. The playback build hook downloads a pinned libmpv binary and checks
its SHA-256, so the first build requires access to the upstream GitHub release.

Application text is generated from `lib/l10n/app_zh.arb`. Generated localization files are not
edited manually. UI/package choices are recorded in
[ADR 0002](docs/architecture/0002-windows-foundation.md).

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

- [我只是想给 Shizuku 的进度条加条波浪](docs/blog/shizuku-wave/README.md)
