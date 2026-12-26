# Capability reuse and dependency candidates

The [roadmap](../roadmap.md) owns delivery order. This registry identifies existing capabilities,
application integration work and unresolved choices. The admission table records integrated foundations; stage rows distinguish reused capabilities
from candidates and link to the relevant integration decisions.

## Admitted foundation

| Stage | Capability | Existing choice |
| --- | --- | --- |
| R0 | Presentation and window | `material_ui` 1.14.0, `material_navigation` 0.1.1, Material Symbols and `window_manager` 0.7.0; retain the shared theme and window adapter |
| R0 follow-up | Theme preference | `nativeapi` 0.6.3 `Preferences`, already packaged through `window_manager`, promoted to a pinned direct dependency |
| R1 | Metadata and artwork | Patched `audio_metadata_reader` 1.8.1 and `image` 4.13.1 for bounded cached previews; TagLib deferred due to build-hook incompatibility |
| R1 | Storage and files | `sqlite3` 3.9.2, `file_selector`, `path_provider` and `path`; retain the existing catalog worker |
| R2 | Playback | Patched `mpv_audio_kit` 0.8.1 with libmpv r29 for desktop; [ADR 0004](../architecture/0004-basic-playback.md) owns native artifacts, licensing and retirement |
| R3 | Session and composition | Existing Dart/Flutter ownership and playback-session operations; add a state-management dependency only for a demonstrated shared-state need |
| R4 follow-up | Tempo-driven wave | BASS 2.4.18.3 + BASS FX 2.4.12.6 offline detection, 40–320 BPM; existing libmpv supplies bounded silent decoding; [ADR 0006](../architecture/0006-playback-tempo.md) owns licensing, estimation limits and retirement |
| R5 | Catalog browsing | Existing SQLite snapshot, Dart background projections, Material tabs, menus and search bar, native ordering preferences |
| R5 | Automatic updates | Dart filesystem notifications, catalog reconciliation and Windows file identity through the existing FFI dependency |
| R6 | Personal collections and exchange | SQLite worker, file_selector 1.1.0, Dart text codecs and Windows path handling in [ADR 0003](../architecture/0003-local-library-storage.md#personal-collections) |
| R6 | Playback and window restoration | Existing session, [SQLite checkpoint and history](../architecture/0004-basic-playback.md#session-recovery-and-history), window_manager and nativeapi preferences |
| R6 | Tag editing | Patched audio_metadata_reader, image, crypto and desktop FFI through the [tag adapter](../architecture/0003-local-library-storage.md#tag-editing) |

[ADR 0003](../architecture/0003-local-library-storage.md) owns the library admissions.
Drift remains an option if later relational/reactive requirements justify migration. Playback
alternatives remain `media_kit` and `flutter_soloud`; consider BASS only for a concrete maintenance
advantage. None is an automatic replacement for a missing application-adapter method.

The theme preference uses the existing MIT-licensed nativeapi/cnativeapi 0.6.3 build artifacts.
The installed `Preferences` API and Windows implementation support scoped string reads/writes;
Windows stores them under `HKCU/Software/NativeAPI/Preferences/Cedarflake.Shizuku`. Keys and values
are bounded ASCII identifiers. `set` reports rejection, and handles require `dispose`. No new
native binary is introduced. The upstream package is still evolving; the pin and settings port
contain API changes. The installed Material 1.14.0 `menu_anchor.0.dart` example and
[MenuAnchor API](https://pub.dev/documentation/material_ui/latest/material_ui/MenuAnchor-class.html)
support the compact text-button menu, keyboard operation and focus return without a custom popup
route. The selected-item marker uses an existing Material Symbol and selection semantics.

Windows accent integration reuses Ame's `DwmGetColorizationColor` read and
`WM_DWMCOLORIZATIONCOLORCHANGED` notification bridge, using the runner's existing DWM link.
The installed nativeapi has no accent-color API. The official dynamic_color 2.1.0 plugin exposes
an initial read but no Windows change stream, so adding it would still require this narrow native
capability. Material continues to own palette generation; the bridge only transports ARGB values.
References: [DWM read](https://learn.microsoft.com/en-us/windows/win32/api/dwmapi/nf-dwmapi-dwmgetcolorizationcolor),
[change event](https://learn.microsoft.com/en-us/windows/win32/dwm/wm-dwmcolorizationcolorchanged),
and [plugin builder](https://github.com/material-foundation/flutter-packages/blob/main/packages/dynamic_color/lib/src/dynamic_color_builder.dart).

## Verification tools

The [architecture suite](verification.md#architecture-checks) uses the Dart team's
`analyzer` 14.8.0 (BSD-3-Clause) as a development dependency. Its syntax tree preserves
directive locations and conditional branches. A parse error fails the check. No parser runs
in the player. Recheck the examples and the production source tree when changing the SDK
or parser version.

## Stage reuse map

| Stage | Capability | Reuse first | Application work or stage-specific check |
| --- | --- | --- | --- |
| R4 | Layout, color and motion | Material components, theme parameters and existing supporting-panel/Slider extensions; official `material_color_utilities` 0.13.0 supplies image quantization/score and `ColorScheme.fromSeed` generates the scheme; Flutter routes, clipping, Hero and animation primitives compose the container transition | Compose the accepted layout; connect artwork changes, bounded caching and fallback; reject stale results. Reuse the official algorithms with bounded decode/disposal; keep content at its own layout size while the container and shared cover transition; no separate motion engine. |
| R4 | Lyrics | Existing metadata readers expose lyrics; `flutter_lyric` 4.1.0 supplies parsing and scrolling presentation | Connect bounded source reads and playback time; configure manual browsing/return and persist offsets. Supply Material styling, keyboard/semantics and reduced motion through public APIs; see the [listening boundary](../architecture/0005-listening-presentation.md). |
| R7 | Windows controls and player forms | Backend media-session channel, nativeapi 0.6.3 tray/menu and global shortcuts, window_manager 0.7.0 and Material UI 1.14.0 | Route media actions through one session owner. Retire window listeners, registrations and media controls on exit. |
| R8 | Playback speed | Existing backend `setRate` and `setPitchCorrection` | Use the media clock for seek, lyrics, waveform motion and Windows media position. Check rate changes, pause/resume and track transitions. |
| R8 | Continuous playback | Backend `setGapless`, prefetch and native playlist capabilities | Reuse one native player across automatic transitions. Mirror only the session's next occurrence and qualify the audio seam separately. |
| R8 | Audio devices | Backend device enumeration, `setAudioDevice`, `reloadAudio` and sample-rate controls | Map device state, reconnect and fallback policy to the application. Qualify actual built-in, USB and Bluetooth outputs; no custom device driver or resampler is planned. |
| R8 | Audio processing | Backend `setReplayGain`, gain controls and typed `setAudioEffects` filters | Select processing order and parameters, persist presets and verify packaged filter support. EQ, loudness and limiting use backend DSP capabilities. |
| R8 | Crossfade | Existing libmpv PCM writer and `mpv_audio_kit` live input | [ADR 0004](../architecture/0004-basic-playback.md#overlap-output) owns the bounded two-input mix and one timed output. |
| R9 | Packaging and qualification | The existing `crypto` SHA-256 implementation, `pub_semver` 2.2.1 for version ordering, WiX 7, Windows SDK MakeAppx, Velopack 1.2.161 with the Cedarflake directory rollback fix, Flutter desktop tooling, `dpkg-deb` and `hdiutil` | Keep replacement with the delivery engine. The application owns verification and orderly shutdown. |

## Evidence and remaining choices

- [Material content color API](https://pub.dev/documentation/material_ui/latest/material_ui/ColorScheme/fromImageProvider.html):
  checked against installed 1.14.0 source and its `dynamic_content_color.0.dart` example.
- [Existing metadata lyrics field](../../third_party/audio_metadata_reader/lib/src/parsers/tags/tag_parser.dart)
  and [container mapping](../../third_party/audio_metadata_reader/lib/src/parser.dart): the library
  already extracts supported embedded lyrics; the R4 inspection result now exposes them.
- [flutter_lyric](https://pub.dev/packages/flutter_lyric/versions/4.1.0) is admitted for parsing
  and scrolling. Material styling and keyboard/semantics are supplied by the integration;
  [R4 admission](../architecture/0005-listening-presentation.md) records its boundaries.
- [SQLite FTS5](https://sqlite.org/fts5.html) supplies search indexing;
  [Dart watch](https://api.dart.dev/dart-io/FileSystemEntity/watch.html) already uses
  `ReadDirectoryChangesW` on Windows. Watch termination/overflow and ambiguous moves still require
  application reconciliation.
- [Backend public API](../../third_party/mpv_audio_kit/lib/src/player/player_api.dart),
  [typed filters](../../third_party/mpv_audio_kit/lib/src/generated/audio_effects_settings.dart) and
  [Windows SMTC](../../third_party/mpv_audio_kit/windows/media_session_smtc.cpp) establish available
  integration surfaces. Current basic-playback acceptance does not qualify these later workflows.
- [nativeapi](https://pub.dev/packages/nativeapi/versions/0.6.3) provides the tray and
  [global hotkeys](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-registerhotkey).
  [MakeAppx](https://learn.microsoft.com/windows/msix/package/create-app-package-with-makeappx-tool) packages the same verified program files for unsigned tests.
- [m3u 1.0.3](https://pub.dev/packages/m3u) and [m3u_nullsafe 1.0.4](https://pub.dev/packages/m3u_nullsafe)
  document whole-string parsing. The application still needs local file admission, Windows path
  resolution, text encoding and export. Reuse Dart's line splitter, codecs and the existing path
  library for this limited format.
- The [R8 plan](../plans/r8-advanced-audio.md#transition-work) covers the pinned filter gap, alternatives and output qualification.

## Selection boundary

Each active stage plan names the reused component/API, its resolved version, relevant official
example/source, integration work and verified gaps. Inspect current project adapters first, then
supported configuration and extension points, then maintained specialized dependencies. A custom
implementation needs a concrete unmet requirement and an owned maintenance boundary. Keep detailed
experiments in the active plan; do not front-load all future feasibility work into R0.

Open source is preferred. Review maintenance, license, dependency compatibility, native packaging,
resource limits and failure behavior before admission, then pin the selected version. A package
name or advertised feature alone is not an integration result. Closed-source integration requires
a concrete maintenance advantage; inspect native binary licenses separately from Dart wrappers.

The Ame reference starts at `rust/src/application/scan_library.rs` and
`rust/src/application/library_synchronization.rs`, plus their identity, checkpoint, cancellation
and recovery collaborators. Adapt these behaviors to the existing Dart-owned music workflows;
Ame's photo schema, dependency graph and measured performance do not become Shizuku requirements.
