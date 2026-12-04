# R0 foundation acceptance

- Date: 2026-12-03
- Result: passed for the implemented Windows shell
- Initial toolchain: Flutter 3.50.0, Dart 3.14.0, locked application dependencies

## Scope

R0 admits the engineering foundation described in
[ADR 0002](../architecture/0002-windows-foundation.md). Library, storage and metadata admission
belong to R1; playback admission belongs to R2. This record does not qualify those capabilities.

## Executed checks

| Check | Observed result |
| --- | --- |
| Formatting and static analysis | Dart formatting passed; Flutter analysis reported no issues. |
| Controller and widget tests | Seven tests passed: joined/repeated close, failed shutdown retry, system close, rejected native close recovery, disposal during pending shutdown, 200% text scale and keyboard return/focus. |
| Windows integration test | The real Windows adapter maximized, restored and resized the window; About opened and returned with Escape. No framework exception was reported. |
| Release build | `flutter build windows --release` succeeded with the pinned SDK. |
| Release window operation | Custom controls and localized accessible names were present. Maximize and the Windows snap menu were observed. Minimize was confirmed by the window inspection tool; activation restored the application. |
| Release About and return | About opened from its entry and Escape returned to the shell. |
| Release shutdown | A single Alt+F4 request exited with code 0. A separate launch closed through the custom title-bar button with code 0. The minimize/restore instance also exited with code 0. |
| Dark appearance | The final build showed readable title-bar icons against the dark surface. |
| Documentation | Local links, UTF-8 and whitespace checks passed. |

Controller/widget evidence uses controlled collaborators. The Windows integration and Release
checks exercise the real adapter. The Release exit results were observed after the native-close
fix; earlier builds with the rejected close request are not acceptance evidence.

## Patched SDK follow-up

The original shell checks above predate SDK graphics admission. The current toolchain is the
patched revision in [ADR 0002](../architecture/0002-windows-foundation.md); Flutter 3.50.0 is no longer
selected. On the patched SDK, all 39 application tests and the native window integration passed,
Release built successfully, and both Alt+F4 and the custom close button produced exit code 0.
The [library acceptance](r1-library-foundation.md) records the affected Release workflow evidence.

## Reusable window check

After changing window ownership or the native adapter:

1. Run the affected controller tests and `flutter test integration_test/window_shell_test.dart -d windows`.
2. Build and launch Release. Check custom controls, About return, minimize/restore, resizing and
   the applicable light/dark appearance.
3. In separate launches, close through the custom button and Alt+F4. Confirm that the process
   actually exits successfully; the submitted-close state alone is insufficient.
4. Recheck failed-close recovery when changing the interceptor or shutdown sequence.

## Qualification boundary

The checks ran on the available Windows x64 development host. Windows 10, clean installations,
additional hardware and package upgrade behavior remain R9 qualifications. The generated
application icon is temporary; the application brand asset is not yet admitted.

CI is configured for formatting, analysis, tests and a Release build. No Git remote is configured,
so hosted CI has not run. Music import, playback and the full regular-player layout are not part
of this shell's acceptance.

## Theme-control follow-up

On the pinned SDK, the Windows Debug client rebuilt successfully. A full process restart retained
Light, and the actual settings menu switched between the light and dark surfaces. Escape closed
the menu and Enter reopened it from the returned focus. Library and queue used matching content
surfaces; the import FAB was flat at rest and retained its hover feedback.

Fourteen affected checks passed: three real-preference/controller checks, three native-channel
lifecycle checks and eight browser tests including theme changes, system-brightness following,
200% text scale at 720 by 560 and save retry after leaving Settings. Analysis reported no issues.
Native accent notifications were exercised through the channel fixture; the operating system's
color settings were not changed during verification. The shared Material seed reads the same DWM
source as Ame; artwork-derived colors remain in R4.
