# ADR 0002: Windows application foundation

- Status: Accepted
- Date: 2026-12-03

## Context

The initial application needs a reproducible Windows shell, Material components, Chinese product
text and an explicit shutdown owner. Dependency admission follows the current stage's needs;
metadata, persistence and audio are evaluated in their own stages.

## Decision

Target Windows 10/11 x64 initially. Pin the complete official Flutter SDK at
`06f1c24345a29b26fc388ca8072f2b03a36a4d82` (`3.51.0-1.0.pre-357`), with Dart
`3.15.0-177.0.dev` and engine content hash `8704787395874d2ec76656b8703cc5ddb1ec3527`.
Use the SDK's generated Windows runner and commit the application dependency lockfile.

This revision contains the Windows ANGLE/D3D11 multithread protection from
[Flutter PR 196897](https://github.com/flutter/flutter/pull/196897). Flutter 3.50.0 has a known
native crash when raster presentation and IO texture uploads run concurrently; its
[stable backport](https://github.com/flutter/flutter/pull/196991) describes the defect and mitigation.
The patch is present in the selected source and engine revision, which Ame has also qualified.
Shizuku validates its own window and library workflows on the complete SDK. Keep `.fvmrc`, CI,
generated files and the lockfile aligned; never mix engine binaries and Dart payloads.
Prefer a fixed stable release containing the repair after its Shizuku checks pass.

| Dependency | Version | Responsibility | License |
| --- | --- | --- | --- |
| `material_ui` | 1.12.0 | Official Flutter Material components and localization delegates | BSD-3-Clause |
| `material_symbols_icons` | 4.2960.0 | Established Google rounded symbols | Apache-2.0 |
| `window_manager` | 0.7.0 | Native window actions, drag/resize regions and Windows snap target | MIT |

Flutter's built-in Material import is deprecated in the selected SDK; use the official
[`material_ui` package](https://pub.dev/packages/material_ui) rather than maintaining equivalent
controls. Use `window_manager`'s current native API, keeping its concrete types in the window
adapter and its platform hit regions in the window frame. Tests drive the same application
controller through a small external window contract.

`WindowController` owns window subscriptions and deduplicates close requests. Application work
registered at the composition boundary must finish before native close. Error feedback permits a
failed shutdown to be retried; a UI widget does not own backend lifetimes.
The native adapter removes its close interceptor before submitting the final close, and restores
it if submission fails. Removing an interceptor after submission would cancel its queued native
deferral. A successful submission keeps controls in the closing state until Windows exits.

The first supported UI language is Simplified Chinese. ARB resources and Flutter's `gen-l10n`
generate application messages. The application explicitly supplies the official Material UI
localization delegates. The selected generator uses the Material UI delegates directly; the old
generator's deprecation-suppression header is removed.

## Alternatives and consequences

The default Windows title bar does not match the accepted integrated application chrome. Reusing
the package's drag, resize and maximize regions preserves native title-bar behavior without
implementing Windows hit testing in the application. Material controls retain keyboard/focus and
semantic behavior. A broader state-management dependency is unnecessary for this shell.

The current `window_manager` major version uses `nativeapi`; its locked native artifacts and
runtime behavior require an actual Windows build and interaction check. Windows 10 compatibility
and clean-machine distribution still require R14/R15 qualification.

## Validation and replacement

Formatting, analysis, controller/widget checks, Windows shell interaction and Release launch/close
checks passed; the [R0 acceptance record](../acceptance/r0-foundation.md) owns the evidence and its limits.
The window contract and shared presentation boundaries permit replacing the native adapter or
upgrading Material without changing library and playback policy.
