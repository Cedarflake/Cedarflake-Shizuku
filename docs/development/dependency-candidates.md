# Dependency candidates

The table records stage-specific admissions and remaining candidates. Each active stage plan selects
and validates what its workflow needs. Admission applies to that workflow only. Inspect the actual
resolved versions, native artifacts, licensing, resource behavior and replacement cost before
extending a dependency's scope.

| Stage | Capability | Candidates |
| --- | --- | --- |
| R1 | Metadata and artwork | `audio_metadata_reader` admitted with bounded-read patch; TagLib deferred due to build-hook incompatibility |
| R1 | Persistence | Direct SQLite admitted; Drift remains an option for later relational/reactive requirements |
| R1 | Folder selection and paths | `file_selector`, `path_provider` |
| R1 onward | State/composition | Built-in Dart/Flutter ownership; Riverpod when it simplifies a real shared state boundary |
| R2 | Playback | Patched `mpv_audio_kit` 0.8.1 admitted for Windows x64 integration under [ADR 0004](../architecture/0004-basic-playback.md); `media_kit` and `flutter_soloud` remain alternatives. BASS only if it materially reduces total work |
| R5 | Synchronization | Dart workflows informed by Ame, with narrow Windows file-identity/change adapters |
| R8-R10 | Transitions, processing and devices | Validate the selected backend at the relevant stage; keep engine types inside its adapter |
| R11 | Lyrics sources and parsing | Selected metadata adapter for embedded lyrics; a maintained Dart LRC parser or a small product-owned parser |
| R12 | System media/tray | Selected backend media-session integration, `audio_service_win`, `tray_manager` |

Open source is preferred. Closed-source integration requires a concrete maintenance advantage.
Do not infer a native binary's license or capabilities from the Dart wrapper's license alone.

The current Ame reference starts at `rust/src/application/scan_library.rs` and
`rust/src/application/library_synchronization.rs`, plus their identity, checkpoint, cancellation
and recovery collaborators. Adapt their behavior to Dart-owned music workflows; the reference's
photo schema, dependencies and measured performance are not Shizuku requirements.

[ADR 0003](../architecture/0003-local-library-storage.md) records the R1 choices and their boundaries.
[ADR 0004](../architecture/0004-basic-playback.md) records the playback candidate comparison,
native artifact and license boundaries, joined-disposal patch and replacement conditions. R2 stage
acceptance remains owned by the [roadmap](../roadmap.md).
