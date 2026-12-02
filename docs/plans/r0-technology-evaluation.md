# R0 technology evaluation

Status: candidate evaluation plan; no listed package is admitted by this document

## Purpose

Support [R0 in the roadmap](../roadmap.md#delivery-sequence) with a small set of candidates and
bounded checks that resolve actual implementation choices. The roadmap owns execution order and
current priorities.

Flutter, Dart-owned application logic and Material 3 are accepted in the
[architecture decision](../architecture/0001-flutter-application-boundaries.md). Windows is the
[product target](../product/overview.md#scope-and-platform). Exact SDK/package versions and the
Windows version/architecture matrix remain to be selected.

## Candidates

| Capability | Candidates | Admission criteria |
| --- | --- | --- |
| Playback through libmpv | [media_kit](https://pub.dev/packages/media_kit), [mpv_audio_kit](https://pub.dev/packages/mpv_audio_kit) | Binding/native-build compatibility; transition, processing and device capabilities; resource lifetime and maintenance cost. |
| Playback and mixing | [flutter_soloud](https://pub.dev/packages/flutter_soloud) | Required transitions and formats; bounded memory; amount of application-owned session orchestration. |
| Closed-source fallback | [BASS](https://www.un4seen.com/bass.html) and relevant add-ons | Material reduction in total integration and maintenance work, including Dart bindings, packaging and licensing. |
| Music metadata | TagLib through [flutter_taglib](https://pub.dev/packages/flutter_taglib) | Native version and Windows artifacts; tag, artwork and lyric behavior for admitted formats. |
| Persistence | [Drift](https://drift.simonbinder.eu/) and SQLite | One persistence owner; bounded queries, transactions, migrations and background execution. |
| State and composition | [Riverpod](https://pub.dev/packages/flutter_riverpod) | Explicit state/resource ownership and composition without duplicate service registries. |
| Folder selection and paths | [file_selector](https://pub.dev/packages/file_selector), [path_provider](https://pub.dev/packages/path_provider) | Standard dialogs and application storage on clean supported Windows installations. |
| Window and tray | [window_manager](https://pub.dev/packages/window_manager), [tray_manager](https://pub.dev/packages/tray_manager) | SDK compatibility; resize, restoration, tray and shutdown lifetimes. |
| System media controls | Selected backend integration, or [audio_service_win](https://pub.dev/packages/audio_service_win) with its required stack | Single Windows media-session owner; required integration code and dependency cost. |
| Scanning and Windows file identity | Dart filesystem APIs plus narrowly scoped plugin/FFI access where necessary | Ame-derived identity, observation, cancellation and recovery scenarios on admitted filesystems. |

Open source is preferred. Consider a closed-source option only when its total integration and
maintenance cost is materially lower. Recheck current maintenance, supported APIs, actual bundled
native versions and licenses at admission; release recency or platform badges alone do not decide.

## Ame reference and Dart adaptation

Use Cedarflake Ame's current implementation as a concrete reference:

- `rust/src/application/scan_library.rs` and its collaborators: scan admission, traversal, progress,
  retained checkpoints, pause/cancel/resume and final publication.
- `rust/src/application/library_synchronization.rs` and its production collaborators: live change
  processing, durable queued work, journal continuity, recovery and runtime retirement.
- File identity, root-location recovery and transactional catalog publication adapters, together
  with their associated regression scenarios.

Shizuku owns these workflows in Dart. Adapt the behavior and useful test scenarios; replace photo
inspection, gallery schema and image-specific caches with music metadata and track relationships.
Keep absolute locations separate from durable track identity, and establish the limits of identity
continuity across moves, volumes and unavailable sources.

Check which Windows identity and change-history capabilities the Dart integration actually exposes.
A live watcher needs explicit handling for missed changes, application downtime and overflow.
Record supported recovery behavior for filesystems or volumes without the admitted change-history
mechanism. Native access, when needed, remains an adapter to a Dart-owned workflow.

## Admission checks

1. Select the SDK and Windows version/architecture matrix. Check native binaries, required runtimes,
   reproducible packaging and operation without developer tools or build-time download utilities.
2. Exercise representative files for every baseline format/container, including Unicode and long
   paths, malformed tags, embedded artwork/lyrics and long recordings. Measure startup, seek and
   memory behavior rather than relying on API availability alone.
3. Probe consecutive-track gaplessness, crossfade/mixing, rapid replacement, equalizer/gain behavior
   and output changes. Record which capability the backend supplies and which orchestration the
   application must own before selecting it.
4. Probe background Dart scanning with bounded work, cancellation and a responsive player/interface.
   Exercise identity-proven moves, missing roots, notification gaps and interrupted persistence
   using small controlled fixtures; plan larger qualification in R14.
5. Verify instance disposal, worker/subscription retirement, error propagation and the proposed
   system-media owner. Include failed initialization and superseded requests.
6. Compare maintenance, native distribution, licensing and the code we would need to own. Record
   selected versions and concrete tradeoffs in their architecture owner, with meaningful evidence
   in `docs/acceptance` when checks have actually run.

R0 outputs are the admitted integration path, recorded capability limits and measured budgets.
R8-R12 own complete transition, processing, device, lyric and system integration.
