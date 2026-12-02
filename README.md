# Cedarflake Shizuku

A Windows local music player implemented with Flutter and Dart. The
[roadmap](docs/roadmap.md) records delivered stages and remaining work. The current application
is an engineering foundation; music import and playback are introduced by later stages.

## Development

Use Flutter **3.50.0**, revision `ab2912035e160d9cad6306df307576da6128ebdb`, and its bundled
Dart SDK. `.fvmrc` records the version; using FVM is optional. Windows builds require Visual Studio
with Desktop development with C++. See the [verification workflow](docs/development/verification.md).

Run commands serially from the repository root:

```powershell
flutter pub get --enforce-lockfile
flutter gen-l10n
dart format --output=none --set-exit-if-changed lib test integration_test
flutter analyze
flutter test
flutter test integration_test/window_shell_test.dart -d windows
flutter build windows --release
flutter run -d windows
```

Application text is generated from `lib/l10n/app_zh.arb`. Generated localization files are not
edited manually. UI/package choices are recorded in
[ADR 0002](docs/architecture/0002-windows-foundation.md).

## Product and implementation contracts

- [Product scope](docs/product/overview.md)
- [Layout and interaction](docs/product/interaction.md)
- [Application boundaries](docs/architecture/0001-flutter-application-boundaries.md)
- [Per-stage implementation and acceptance](docs/development/verification.md#stage-implementation-plan)

Local music, extracted artwork and development tools are excluded from source and release packages.
