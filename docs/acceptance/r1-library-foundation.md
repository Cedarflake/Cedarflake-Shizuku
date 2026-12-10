# R1 library foundation acceptance

- Date: 2026-12-03
- Toolchain: Flutter `3.51.0-1.0.pre-357`, revision `06f1c24345a29b26fc388ca8072f2b03a36a4d82`
- Environment: Windows x64 development host, production renderer, isolated application data

## Scope

This record covers the folder-import and catalog workflow in
[ADR 0003](../architecture/0003-local-library-storage.md). Playback, automatic synchronization and
full music browsing remain separate roadmap stages. All media used here is synthetic and project-owned.

## Executed checks

| Check | Observed result |
| --- | --- |
| Static and behavioral checks | Formatting and analysis passed. The full 58-test suite passed before the final gateway fixes; all 20 affected gateway/cache tests then passed with those fixes, including migration and Unicode path identity. Unchanged UI and parser results were retained. |
| Metadata and resource limits | MP3, FLAC, WAV, M4A, Opus and Ogg fixtures retained original metadata; untagged audio used the original filename. Raw AAC remained in the catalog with an inspection warning. Oversized ID3/FLAC declarations, artwork dimensions, per-read and cumulative parser limits passed. |
| Native integration | The actual Windows adapter passed maximize/restore/resize/About return. The library integration passed in a 720 × 560 native window at 200% text scaling with reduced motion: import, original titles, overlay navigation and focus return, scrolling to issue details, rescan identity and database reopen. |
| Catalog ownership and schema | Actual Windows file locks rejected a second gateway and released after close. Newer schemas were refused without changing their data or retaining the lock; controller retry preserved the specific failure. |
| Cache and parser limits | Ten cache checks passed for initialization, byte/file budgets, replacement, cancellation, retry, publication failure, SQLite error propagation and reparse preservation. MP3 continuous-tag and first-frame search limits passed alongside normal multiple-tag input. |
| Upgrade and write recovery | Schema-1 records migrated in bounded batches while preserving tracks and pending work; duplicate Unicode Windows paths converged to one issue. Injected migration failure rolled back and released the catalog. Injected scan database failure retained work and completed after retry. |
| Release build and startup | The patched SDK built Release and opened the production library with its custom window controls. |
| Native folder picker | Import opened the Windows folder picker. Escape left the library unchanged and returned focus to Import; Enter reopened the picker. Selecting the fixture folder began scanning. |
| Initial import | 1,006 valid audio files in a nested Unicode folder produced 1,006 tracks. A corrupt MP3 and unsupported raw-AAC metadata were reported individually. Non-audio content was ignored. |
| Import measurement | The 1,006-track import completed in 2.472 s, measured from the first observed scanning state to its terminal state at 50 ms sampling intervals. Process working set was 87.08 MiB before import and peaked at 113.55 MiB during sampling. |
| Browsing and feedback | Release displayed paged results, advanced from page 1 to 2 and opened source status and individual file details. The ink-surface defect found by native integration was corrected at the window frame. |
| Stop and resume | With 5,000 additional fixtures, Stop retained 4,025 tracks and displayed a continuation action. Resume completed with 6,006 tracks. The worker's 1,000-entry behavioral check also met the under-one-second local cancellation target. |
| Unexpected exit | A dedicated Release process was terminated while the source was scanning at visited count 8 with 18 pending records. Reopen displayed an unfinished scan; continuation converged to 6,006 distinct paths, no pending work and SQLite integrity result `ok`. |
| Unavailable source | Temporarily moving only the synthetic source directory made the source unavailable while retaining 6,006 tracks. Restoring its original location and continuing completed successfully. |
| Close during active import | With 6,000 further fixtures, the custom close button exited Release with code 0 while import was active. The catalog retained 7,362 tracks, 9,908 pending entries and a stopped state; SQLite integrity remained `ok`. |
| Final Release recovery | Release built with the final gateway/cache changes. Reopen migrated the retained schema-1 catalog and resumed to 12,006 distinct tracks with no pending work. All 7,362 previous track IDs and paths remained unchanged; schema was 2 and SQLite integrity was `ok`. |
| Two-window recovery | The second Release window displayed the specific catalog-in-use message. Closing the first window released the catalog; Retry in the second loaded all 12,006 tracks. Custom close and Alt+F4 each produced exit code 0. |
| Source preservation | All 12,008 synthetic source files passed SHA-256 comparison after final recovery: the 6,008 recorded values matched and the 6,000 further WAV files matched their original generated bytes. |
| Runtime logs | The exercised Release sessions recorded the normal Impeller backend announcement and no native exception or EGL context-loss output. |

The timing workload contains 1,000 very short untagged WAVs and six encoded metadata fixtures.
It establishes the local workflow measurement, not a throughput estimate for a full-length music
collection. Broader hardware and large-library qualification belongs to R9.

## Ogg page-boundary follow-up

On 2026-12-10, 54 metadata, parser-budget, SQLite and local-listening checks passed. The 15 new
metadata cases cover continued final packets, split comment fields, continued vendor text,
oversized declarations and truncated input. Source preservation and file release remain covered.

The current Windows Debug application imported five previously rejected, repaginated Opus fixtures
into an isolated catalog: five tracks, zero issues and the expected tags and three-second duration.
The production import controller was invoked through Flutter's debug service; the native picker
was not re-exercised. The application completed its normal shutdown and the process exited.

## Exit review

R1 exit conditions passed on the available Windows x64 development host. The final Release logs
contained only the normal renderer announcement. Required library operations, recovery, source
preservation, keyboard/focus behavior and scaled native-window checks have executed evidence.
Windows 10, clean-machine packaging and broader hardware remain R9 qualification work.

## Reusable verification

1. Run the affected library tests and `flutter test integration_test/library_flow_test.dart -d windows`.
2. Build Release with the selected SDK. Set `SHIZUKU_DATA_DIRECTORY` to an isolated scratch directory.
3. Import redistributable nested fixtures through the native picker; exercise cancel/return, progress,
   issues, navigation, pagination and source recovery.
4. Stop or close an active import, reopen and continue. Compare stable IDs, total/distinct paths,
   retained work and database integrity. Limit forced-exit injection to the verified acceptance process.
5. Compare source hashes. Inspect runtime logs and confirm normal process exit after UI shutdown.

No real music collection is required. No Git remote is configured, so hosted CI has not run.
