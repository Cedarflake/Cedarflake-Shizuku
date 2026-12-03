# Current application architecture

Status: implementation map

This document maps the implemented modules, call paths and resource owners. Accepted decisions
remain in the ADRs below; delivery order and stage status remain in the [roadmap](../roadmap.md).
Directory and naming rules belong to the [repository layout](../development/repository-layout.md).

## Composition and dependency direction

Shizuku is a Windows Flutter application with Dart-owned workflows. Controllers use Flutter's
`ChangeNotifier`; widgets receive controllers and callbacks through constructors and observe them
with `ListenableBuilder`. There is no global service registry or additional state-management framework.
Domain values are plain Dart. External capabilities have typed ports at actual replacement boundaries.

```mermaid
flowchart LR
  Bootstrap[Application composition] --> UI[Presentation]
  Bootstrap --> App[Application controllers]
  Bootstrap --> Adapter[External adapters]
  UI --> App
  UI --> Domain[Domain values]
  App --> Domain
  App --> Port[Capability ports]
  Adapter -. implements .-> Port
  Adapter --> External[SQLite / filesystem / libmpv / Windows]
```

These are dependency relationships, not an event bus. Window chrome also uses the admitted
package's native hit-region widgets, as specified in [ADR 0002](0002-windows-foundation.md).
Concrete engine/database objects do not appear in library or playback widgets.

[main.dart](../../lib/main.dart) calls [bootstrap.dart](../../lib/app/bootstrap/bootstrap.dart).
Bootstrap registers native licenses and configures the native window before `runApp`.
`_ApplicationHost` constructs the library, playback, activation and window owners, injects their
concrete capabilities, and connects joined shutdown. Folder selection is an injected callback.
[ShizukuApp](../../lib/app/presentation/shizuku_app.dart) assembles the theme, localization, focus
policy, window frame and playback workspace; it maps catalog tracks into playback requests.

## Module map

| Module | Current responsibility | Main entry |
| --- | --- | --- |
| `app/bootstrap` | Production factories, storage location, startup and ordered shutdown | [bootstrap.dart](../../lib/app/bootstrap/bootstrap.dart) |
| `app/activation` | Validate forwarded local-file requests, restore the existing window and request replacement playback | [ActivationController](../../lib/app/activation/activation_controller.dart), [NativeActivationSource](../../lib/app/activation/native_activation_source.dart) |
| `app/window` | Window state/actions, close retry, native frame and drag/resize regions | [WindowController](../../lib/app/window/window_controller.dart), [NativeWindowBackend](../../lib/app/window/native_window_backend.dart) |
| `features/library` | Folder registration, read-only inspection, catalog pages, scan progress, stop and recovery | [LibraryController](../../lib/features/library/application/library_controller.dart), [LibraryPage](../../lib/features/library/presentation/library_page.dart) |
| `features/playback` | Single-track selection, serialized controls, replacement, failures and native retirement | [PlaybackController](../../lib/features/playback/application/playback_controller.dart), [PlaybackWorkspace](../../lib/features/playback/presentation/playback_workspace.dart) |
| `features/settings` | Settings presentation and About entry; no preference store exists yet | [SettingsPage](../../lib/features/settings/presentation/settings_page.dart) |
| `app/presentation`, `l10n` | Shared theme/layout, pointer-versus-keyboard focus policy and generated Chinese messages | [ShizukuApp](../../lib/app/presentation/shizuku_app.dart) |
| `windows/runner` | Primary-process arbitration and acknowledged activation handoff before creating Flutter | [single_instance.cpp](../../windows/runner/single_instance.cpp) |

The feature layers have different jobs:

- `domain`: library/source/inspection values and playback track/snapshot/phase/failure values.
- `application`: controller operations, request authority, recovery and capability contracts.
- `adapters`: SQLite/isolate transport, metadata parsing, artwork cache, Windows file access and libmpv.
- `presentation`: pages, navigation, controls, focus, animation and transient interaction state.

Only layers with actual responsibilities exist. `SettingsPage` is currently reached through
`LibraryPage`'s navigation state; it is not a separate routed application. Music sources belong to
the library's folders tab. The library sends a `TrackSummary` through a callback; it does not import
or create the playback backend.

## Capability boundaries

| Contract | Caller | Implementation and execution boundary |
| --- | --- | --- |
| [LibraryGateway](../../lib/features/library/application/library_gateway.dart) | `LibraryController` | [SqliteLibraryGateway](../../lib/features/library/adapters/sqlite_library_gateway.dart) sends commands to a dedicated Dart isolate. Its worker owns traversal, SQLite and scan publication. |
| [AudioMetadataReader](../../lib/features/library/application/audio_metadata_reader.dart) | Library worker | [DartAudioMetadataReader](../../lib/features/library/adapters/dart_audio_metadata_reader.dart) wraps the admitted parser; synchronous inspection runs on the worker. |
| [PlaybackBackend](../../lib/features/playback/application/playback_backend.dart) | `PlaybackController` | [MpvPlaybackBackend](../../lib/features/playback/adapters/mpv_playback_backend.dart) maps engine events/errors and joins native close. |
| [WindowBackend](../../lib/app/window/window_controller.dart) | `WindowController` | `NativeWindowBackend` wraps `window_manager`; package-specific objects stay at the platform boundary. |

The activation channel is a separate narrow transport into `ActivationController`, not another
playback engine. It has bounded startup buffering and forwards the latest usable file request.
The window controller's `beforeClose` callback links resource owners without importing feature logic.

## Main call paths

### Import and catalog refresh

1. The rail import action invokes the injected native folder picker and passes its result to
   `LibraryController.importFolder`.
2. `SqliteLibraryGateway` submits an import command. The worker registers or resumes the source,
   retains scan work in SQLite and starts inspection. Command acceptance is not scan completion.
3. The worker checks file access, reads metadata, stores admitted artwork, and publishes each track
   with its work-item retirement transaction. Source bytes remain untouched.
4. Throttled change events make the controller request a bounded `LibrarySnapshot`. Revision checks
   prevent an older refresh from replacing newer state. The page displays source/track/issue summaries.
5. Stop and close await active work; interrupted scans retain recoverable state.

Current scan orchestration lives in the gateway worker. There is no separate automatic-sync service
or filesystem watcher. [ADR 0003](0003-local-library-storage.md) owns this boundary and the later
reconciliation coordinator boundary.

### Playback and presentation

1. A catalog selection is mapped to `PlaybackTrack` by `ShizukuApp`. An external file reaches the same
   `PlaybackController.playTrack` operation through activation, without registering a library source.
2. The controller serializes work, retires the previous backend, creates/opens the next one and applies
   the latest accepted controls. Generation and seek revisions reject superseded results.
3. Backend updates produce `PlaybackSnapshot`. The browser, bottom bar and Now playing share this
   controller. They do not own native playback or independent copies of its state.
4. `PlaybackWorkspace` owns only page transitions, return focus and the shared bar's placement.
   It preserves browsing state while the now-playing surface is open.
5. `PlaybackProgress` owns drag preview and bounded display interpolation; `PlaybackSeekTrack` owns
   the wave phase and track painting extension. Native Slider retains input, semantics and focus.
   These animations do not change the backend clock or issue seeks during ordinary playback.
6. `PlaybackVolumeControl` composes native Slider/IconButton/MenuAnchor. Mute/restore policy and the
   last nonzero volume belong to `PlaybackController`, not the panel's visibility state.

There is currently one source lifetime at a time. Serialized commands are not a playlist or playback
queue. [ADR 0004](0004-basic-playback.md) owns replacement and progress-presentation decisions.

### Shutdown

`WindowController.requestClose` awaits the composition callback in this order:

```text
NativeActivationSource.beginClose
  -> PlaybackController.retire
  -> LibraryController.retire
  -> native window close
  -> window subscription/backend retirement
```

A failure before native close leaves the retry action available. Normal shutdown joins operations;
widget `dispose` also releases its owned listeners, focus nodes and animation controllers.

## Resource and data ownership

| Resource | Owner and retirement |
| --- | --- |
| Application controllers and activation source | `_ApplicationHost`; joined close is composed before native window close |
| Catalog directory lock, request ports and worker exit | `SqliteLibraryGateway`; joins worker exit before releasing the lock |
| SQLite connection, retained scan work and artwork cache | Library worker; stop/close joins active inspection and close retires the database |
| Native player and engine-event subscriptions | `MpvPlaybackBackend`; `PlaybackController` joins close on replacement/shutdown |
| Pending playback intent, progress and mute state | `PlaybackController`; in-memory session state |
| Navigation/drag previews, focus and animation controllers | Their presentation widgets; disposed with the widget lifetime |
| Window event subscriptions and native close interceptor | `WindowController` and `NativeWindowBackend` |

The application-support directory contains `library.sqlite` (sources, tracks, work and issues), its
SQLite sidecars, `library.lock` and the derived `artwork` cache. Source music stays outside this store.
Cache eviction preserves catalog metadata. `SHIZUKU_DATA_DIRECTORY` provides isolated acceptance
storage; it is not a music-source setting. Catalog migrations, identity and resource limits are owned
by [ADR 0003](0003-local-library-storage.md).

Playback queue/history, favorites, persistent player preferences, automatic synchronization and lyrics
are not implemented stores or services. Their delivery remains in the roadmap; this map does not
introduce placeholder interfaces for them.

## Decision and dependency owners

- [ADR 0001](0001-flutter-application-boundaries.md): feature layers and application ownership.
- [ADR 0002](0002-windows-foundation.md): pinned SDK, Windows shell, Material components and activation.
- [ADR 0003](0003-local-library-storage.md): catalog, inspection, cache and source preservation.
- [ADR 0004](0004-basic-playback.md): playback engine, joined retirement and progress presentation.

[pubspec.yaml](../../pubspec.yaml) and [pubspec.lock](../../pubspec.lock) own selected dependencies.
The two patched path dependencies have explicit provenance and replacement conditions:
[audio_metadata_reader](../../third_party/audio_metadata_reader/UPSTREAM.md) and
[mpv_audio_kit](../../third_party/mpv_audio_kit/SHIZUKU_PATCH.md). Neither local patch changes the
application's feature boundaries. [Verification](../development/verification.md) defines applicable
checks; stage evidence stays in `docs/acceptance`.
