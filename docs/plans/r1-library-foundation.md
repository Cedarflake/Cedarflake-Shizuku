# R1 library foundation

Status: implementation plan prepared; dependency admission and implementation pending

## Outcome and boundary

Import an explicitly selected music folder, inspect its files without modifying them, persist the
catalog and show imported tracks with original-language titles and available artwork. The complete
workflow includes progress, individual file failures, cancellation, restart and retained work.

R0 has passed its [exit review](../acceptance/r0-foundation.md). R1 validates metadata, persistence,
folder selection and filesystem access. Playback belongs to R2; queue behavior to R3; full
album/artist/genre browsing and search to R4; automatic synchronization and move recognition to R5.
Lyrics parsing and playback synchronization remain R11 work.

## Current-stage capability checks

Use the [candidate registry](../development/dependency-candidates.md) to choose versions only after
checking maintained APIs, licenses and Windows packaging. Admit the smallest dependency set that
supports this workflow.

| Boundary | Required evidence before integration |
| --- | --- |
| Metadata and artwork | Read self-generated MP3, FLAC, WAV, AAC/M4A, Opus and Ogg fixtures. Preserve Unicode tags and paths. Distinguish absent tags, unsupported inspection and invalid files. Bound native work and artwork allocation; prove worker retirement. |
| Catalog storage | Real SQLite transactions, stable track/source identifiers, idempotent re-import, retained scan work and reopen after interruption. Keep SQL and engine types inside the adapter. |
| Folder and filesystem access | Real folder selection and cancellation, path normalization, duplicate/overlapping roots, access failures and bounded traversal. Skip reparse traversal and cloud-only files without hydrating them. |
| Application storage | Use application-scoped catalog and cache locations; no development paths or source-folder writes. |

Metadata support does not establish decoding/playback support. Keep files with missing tags usable
with filename fallback; report inspection failures individually rather than abandoning the folder.

## Ame reference

Adapt the lifecycle and failure behavior from `rust/src/application/scan_library.rs` and its
`execution_registry`, `traversal`, `publication`, `resumption` and `terminal_retirement` collaborators.
The current implementation separates active execution, retained checkpoints, publication and
cleanup. Preserve those distinctions where they apply to import; implement the music workflow in Dart.

Use `library_synchronization.rs` as a compatibility reference for later continuity/recovery work.
Do not bring automatic watchers, journal reconciliation or photo-specific storage into R1.

## Implementation sequence

1. Validate and pin the current-stage dependencies with small redistributable fixtures. Record
   admitted versions, relevant limitations and any necessary workaround in an architecture decision.
2. Define music source, inspected track, scan progress, issue and terminal-state values. Introduce
   ports for inspection, catalog storage and filesystem access; keep widget code independent of them.
3. Implement the catalog and derived-artwork storage. Persist stable identity and a retained-work
   checkpoint atomically with each published batch. Re-importing the same source cannot duplicate tracks.
4. Implement the Dart import coordinator and background work. Bound in-flight inspection, buffered
   entries, result batches and progress updates. Cancellation stops admission of new work, joins or
   terminates the owned worker, saves recoverable progress and then publishes the stopped state.
5. Connect the folder-import action in the navigation rail to source registration and scanning.
   Show an initial library view with bounded track results, artwork fallback and a sources/settings
   surface. Present only working destinations and operations; introduce later navigation with its stage.
6. Integrate progress, stop, retry and retained-scan resume. Restart restores the catalog and offers
   continuation of interrupted work. A missing root retains its catalog entries and a recovery action.
7. Connect application shutdown to worker and database retirement, preserving the verified window
   close path. Exercise the full workflow before updating the roadmap.

## Owners

| Path | Responsibility |
| --- | --- |
| `lib/features/library/domain` | Source/track identity, inspection results and scan state |
| `lib/features/library/application` | Import lifecycle, cancellation, recovery and external contracts |
| `lib/features/library/adapters` | Metadata, SQLite, filesystem, folder selection and artwork cache |
| `lib/features/library/presentation` | Import entry, source management, scan feedback and initial track view |
| `lib/app/bootstrap` | Production composition and ordered shutdown |
| `lib/app/presentation`, `lib/l10n` | Shared rail/frame integration and localized application text |
| `test`, `integration_test` | Fixture-backed workflow, persistence and Windows interaction checks |

## Acceptance and exit criteria

- Import a nested fixture folder containing Unicode names, missing tags, embedded artwork,
  unrelated files and a corrupt audio file. Valid entries appear; individual issues remain inspectable.
- Re-import the folder and restart the application: stable IDs and counts remain correct, and
  persisted metadata and artwork references reopen successfully.
- Cancel during traversal and inspection, then resume. The UI shows stopping until work actually
  retires; no stale result appears afterward and no track is duplicated. Target cancellation within
  one second on the local fixture set; isolate a stalled native operation rather than blocking the UI.
- Interrupt an active scan and reopen. Retained work has an explicit resume path; unavailable roots
  preserve existing catalog data. No successful completion is shown for unfinished work.
- Exercise at least 1,000 fixture entries. Record time, memory and interaction behavior while importing;
  results and work queues stay bounded. R14 owns broad hardware and large-library qualification.
- Verify keyboard entry, picker cancellation, focus return, narrow windows, 200% text scaling,
  progress/retry feedback and close during import in the real Windows application.
- Compare source hashes before and after acceptance. No source content, tags or artwork is modified.
- Formatting, analysis, meaningful behavioral/integration checks and Release build pass. Resolve
  major interaction or data-integrity defects and record evidence before starting the R2 plan.
