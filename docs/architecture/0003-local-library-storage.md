# ADR 0003: Local library storage and inspection

- Status: Accepted
- Date: 2026-12-03

## Context and decision

Library import needs persistent identity, bounded background inspection and recovery without changing
source media. `LibraryController` owns user operations and shutdown. `LibraryActivity` resolves
scan progress and one-time results, including scans that end before their first progress update.
Presentation consumes these results and the typed source, track and issue summaries.

`SqliteLibraryGateway` owns the catalog lease and a single worker connection. The worker
schedules typed commands and interrupts background work for foreground writes. Each
`CatalogJob` owns its cancellation and decoder lifetime. `SourceCatalog` owns source changes,
`SourceScan` handles enumeration and checkpoints, and `CatalogReader` maps SQLite rows to
domain values. Playback policy stays outside this worker.

| Dependency | Selected version | License | Responsibility |
| --- | --- | --- | --- |
| `audio_metadata_reader` | 1.8.1 with the documented reader patches | MIT | Read-only music tags, duration and embedded images |
| `image` | 4.13.1 | MIT | Bounded first-frame decoding and preview encoding in the library worker |
| `sqlite3` | 3.9.2 | MIT wrapper; SQLite public domain | Catalog and retained scan work |
| `file_selector` | 1.1.0 | BSD-3-Clause | Native folder and file selection, including save destinations |
| `path_provider` | 2.1.6 | BSD-3-Clause | Default application storage |
| `path` | 1.9.1 | BSD-3-Clause | Platform paths |
| `ffi` | 2.2.0 | BSD-3-Clause | Desktop file attributes, identity, write leases and verified replacement |
| `native_toolchain_c`, `hooks`, `code_assets` | 0.19.6, 2.2.0, 2.2.0 | BSD-3-Clause | Compile the POSIX adapter with the target headers using the existing Dart build toolchain |

`flutter_taglib` 1.7.0 requires `code_assets` 1.x, while the admitted window stack requires 2.x.
The chosen Dart parser resolves with the existing dependency graph and can be exercised with small
fixtures. Its [upstream package](https://pub.dev/packages/audio_metadata_reader/versions/1.8.1)
supports the required tagged containers. Raw AAC retains its original filename with unknown tags.

Drift remains a candidate if relational queries and reactive storage need it. The initial schema
uses the maintained SQLite binding directly, avoiding a second generated database model while
retaining transactions, unique constraints and an explicit repository boundary.

## Resource and data boundaries

- The gateway holds an operating-system file lock for the catalog directory before starting its
  worker. A second instance cannot reset scan state or publish competing IDs. Closing joins the
  worker before releasing the lock; failed startup also releases it. Incompatible schemas are refused
  with a distinct startup failure and are not rewritten.
- One import runs at a time. Durable work is held in SQLite. Publish the complete ordered
  track metadata snapshot once per change over the gateway's ordered reply port. Concurrent
  reads and progress updates reuse the list. A completed or stopped rescan of a
  previously complete source can also reuse it when no tracks or artwork references
  changed. Always refresh after recovery from an unavailable source, since availability
  affects the visible tracks independently of their file metadata. Fetch missing counts
  with source summaries.
  The catalog and projections share the domain comparator, including case normalization
  and stable track-ID ties. Collection actions use the displayed query's selection rules.
  Each of the up to 128 sources reports whether it has issues. For the selected source, the worker
  returns the unresolved count and up to 100 records in path-key order per read. The dialog
  caches at most three batches and refreshes the visible range after a retry.
  Flutter's default range maintenance keeps offsets in bounds but can leave a gap when
  wrapped paths increase the estimated extent. Use [ScrollPhysics.adjustPositionForNewDimensions](https://api.flutter.dev/flutter/widgets/ScrollPhysics/adjustPositionForNewDimensions.html)
  to keep a view already at the end aligned with the last issue.
  Progress publication is throttled.
- Manual issue recovery snapshots the selected paths in the worker's temporary queue.
  It shares the scanner's exclusion, cancellation and publication rules. Batch boundaries
  do not truncate the selection. Preserve durable scan work and unrelated sources.
- Song information resolves the catalog path at invocation. An isolated read reuses the
  bounded tag parser and a paused, local-only libmpv client. Reject changed file snapshots,
  close the client and discard late results after the dialog closes. This read has no
  catalog writes or dependency on the active playback engine.
- Enqueue directory entries in bounded batches and yield between them. Keep the parent
  pending until enumeration finishes. If the root is still pending on resume, discard
  its partial listing in batches and read the current entries and their types again.
  Never hold a write transaction across directory I/O.
- Publication writes track metadata and retires the work item in one transaction. Artwork I/O
  completes before that transaction. Re-import preserves track IDs and skips unchanged files
  without known inspection issues. A successful retry replaces the previous issue atomically.
  Database failures retain current work and fail the scan instead of becoming file warnings.
- Stop and shutdown join active work before retiring the worker and database. Interrupted or
  unavailable sources retain their catalog and work. Never mark an unavailable source complete.
- When resuming past the root, reconcile the whole tree before completion to find changes
  in previously visited directories.
  Report this pass separately without changing the saved visit count.
- Scanning skips reparse points and offline/recall placeholders and rejects overlapping roots.
  It opens source media read-only. Explicit [tag editing](#tag-editing) owns media writes.
- Derived artwork is stored separately, with 256 MiB and 4,096-file limits enforced before each
  write, including the temporary file. Initialization removes orphaned and partial files;
  cancellation does not postpone the budget. Eviction clears derived references and marks their
  artwork revision for rebuilding on the next scan, while retaining track metadata.
  Publish those changes even if a scan or issue retry stops during initialization.
  A cover write failure reports an inspection issue and still publishes the track.
  The adapter retains at most
  8 MiB per image and admits PNG/JPEG headers within 4096 × 4096 and 16 Mi pixels. Other artwork
  retains the track with an inspection warning and the default image.
  The worker uses image 4.13.1's pixel-bounded PNG/JPEG decoders and decodes only the first frame.
  Cached previews have a longest edge of at most 512 pixels and an encoded limit of 256 KiB.
  Oversize encodings retry at 256 and 128 pixels. PNG retains transparency, and JPEG uses quality 85.
  The preview digest participates in the cache path so replacement artwork cannot reuse a
  stale Flutter image at the same size and modification time.
  The current track's listening reader independently reads the original embedded artwork, so
  preview sizing does not reduce now-playing artwork or theme-color quality.
- The Alpha application creates the current schema for a new catalog and refuses incompatible
  versions without modifying them. Incompatible conversions require an independent offline
  SQLite backup, a transaction, identity comparison and integrity checks.
  The additive v5 `song_identity` table is initialized in the exclusive startup transaction.
  A trigger assigns a unique token to every new track. Moves and rescans keep the token.
  Each legacy offset key belongs to the oldest surviving track that used its original path.
  The association is fixed before scans resume and expires when that track is removed.
  Album artist, disc and track numbers come from the existing metadata reader when available.
  On v6, the same startup transaction adds nullable birth and modification timestamps in
  nanoseconds to tracks and issues, plus the physical file key to issues. Existing rows
  acquire this evidence at inspection. A previously dismissed file with the same size and
  modification time keeps its dismissal if that inspection still finds it unplayable.
  Older v6 readers use explicit column lists and can reopen the extended catalog.
- The catalog worker starts [Dart directory watches](https://api.dart.dev/dart-io/FileSystemEntity/watch.html)
  before reconciling registered sources. A short per-source batch collects up to 256 changed
  paths. Directory changes, observer loss, ambiguous events and larger bursts require a complete
  enumeration. Startup also checks changes made while the app was closed. On Linux, where
  Dart watches are nonrecursive, the scanner attaches each directory before listing it.
  A worker shares 4,096 watches across all sources. Missing coverage schedules another
  reconciliation after one minute. The next full pass retires obsolete subscriptions.
  Stopping, removing or closing a source releases its watches and retry timer.
- Only an available root and a completed enumeration can establish absence. Preserve
  records and issues at and below a skipped link or unreadable directory while reconciling
  its fully enumerated siblings. Record a skipped link when it hides catalog tracks.
  Offline roots keep their records. Cleanup rechecks missing paths and their accessible
  ancestors before removing catalog entries. For unplayable files, verify the selected
  source, count and file signatures
  before atomically retiring the affected tracks and marking their issue signatures
  `dismissed`. Exclude these signatures from menus, review and retries. Both manual scans
  and automatic synchronization skip them until the recorded file signature changes. Manual
  scans own durable checkpoints and take precedence over background checks. Explicitly stopped
  sources remain stopped. Shutdown cancels observers, timers and work before closing SQLite.
- The Windows adapter reads [FILE_ID_INFO](https://learn.microsoft.com/en-us/windows/win32/api/winbase/ns-winbase-file_id_info)
  with a read-only handle. A unique volume and file identifier, an absent old path and a
  matching signature can establish a move. Confirm absence using a metadata operation that returns its own error code.
  Inaccessible and ambiguous candidates remain separate. Explicit root rebinding checks identity
  or evidence from existing tracks before atomically updating paths and the scan checkpoint.
- The [POSIX adapter](../../native/posix_file.c) uses Linux `statx` when available and
  falls back to `lstat`. macOS supplies birth time through `lstat`. File signatures combine
  size, modification time and physical key with the available higher precision timestamps.
  Scans, issue recovery, cleanup and detached-song checks share this evidence. Recheck
  the snapshot after inspection before publishing metadata.
  A move needs a unique device and inode match, a single link, an absent old path and a
  matching signature. Without birth time, require matching sub-millisecond modification
  evidence. Coarse or conflicting evidence keeps the prior token and personal references
  separate from the new recording. Retire a stale physical key with the new catalog or
  playlist write so the songs remain independently selectable. A link cannot establish a move.
  Fold paths only on Windows. Preserve case in POSIX paths, even on volumes that
  can resolve two spellings to the same file. Group by the host's path separator.
- LibraryBrowser evaluates the requested view over the catalog snapshot. Large projections run
  off the UI isolate with at most one running job and one pending query. A newer request retires
  the previous result. Per-tab ordering uses the same scoped preference API as the theme.
- The worker probes local audio with the bundled decoder and a silent output. Windows ACM
  handles IMA ADPCM WAV on Windows. Linux and macOS decode IMA in libmpv r29.
  The RIFF reader uses the exact sample count for complete IMA blocks. On MP3 metadata errors, a bounded ID3v1 recovery reads the last
  128 bytes and uses strict UTF-8 or Windows code pages with filename corroboration or a
  unique interpretation. Uncertain fields use display fallbacks.
- For MP3 files under ten minutes, conflicting durations or filler blocks can trigger a second
  silent decode with a three-second timeout. A measured end takes precedence over an inaccurate
  stream duration in the playback bar. Both clients close when the operation ends.

The maintained [image package](https://pub.dev/packages/image/versions/4.13.1) supplies preview
decoding, resizing and encoding through its public APIs; no image codec is implemented locally.
It is pure Dart and adds no native library. Its [MIT notice](https://pub.dev/packages/image/license)
is included through Flutter's package license collection. Existing input limits remain in force
before preview generation, and decoding runs outside the UI isolate.

The parser originally allocated directly from declared tag lengths. A local copy applies allocation
and cumulative-read limits at its shared Buffer boundary; the original license is retained. The
[upstream record](../../third_party/audio_metadata_reader/UPSTREAM.md) owns the patch, limits and
removal condition.

## Personal collections

The v5 to v6 migration runs inside the startup transaction. It preserves row IDs, tokens and
legacy lyric-offset keys, makes folder ownership optional and checks foreign keys before commit.
The pinned SQLite build supports [removing a NOT NULL constraint](https://www.sqlite.org/lang_altertable.html).
A track stays in the catalog while any registered folder, playlist or favorite refers to it.
Removing the last reference prunes the catalog entry. A missing file keeps its references.
A detached recording is checked in batches of up to 128 without enumerating its directory.

The chooser, M3U importer and catalog writer share
[PlaylistMembership](../../lib/features/library/domain/personal_library.dart). A matching
track ID or known physical file key identifies a duplicate. Missing keys on different tracks
provide no evidence of a match. For a single unindexed external song, the worker can look up
its key without importing a row. The confirmed write checks file identity again and enforces
membership in the transaction. The first occurrence keeps its position.

[LibraryController](../../lib/features/library/application/library_controller.dart) reserves
the import before opening the picker. It owns the job across page changes and publishes one
outcome. The worker distinguishes import cancellation from scan and tag cancellation. Keep the
stop state until the import itself settles, including when the acknowledgement arrives first.

A revision guards reorder, removal and editor saves against
a stale view. Albums use the folded album title and host parent directory in both the
browser and the store. Album membership and individual likes are independent. Custom playlist
covers live in SQLite. Cache eviction cannot reset one to automatically selected artwork.

The [local playlist adapter](../../lib/features/library/adapters/files/local_playlist.dart) accepts
at most 16 MiB and 100,000 entries. Resolve local paths relative to the playlist and exclude
network locations and streams. M3U8 is UTF-8. Legacy M3U can fall back to the Windows code
page. Export UTF-8 in list order, protecting relative names that start with a comment marker.
New detached rows are hidden until the membership transaction commits. Cancellation and
startup prune unreferenced rows. A verified file move joins the import transaction.

When a folder is explicitly rebound, an independent playlist may already reference the
destination path. Only reconcile matching file identities, matching copy signatures or
unresolved path placeholders. Reject conflicting evidence before changing references.
Keep the folder song's token, combine likes and listening totals, and retain the first
occurrence in each playlist. Update saved queues in the same transaction. A live player can
still refer to the merged token in its queue, detached song, pending checkpoint or listening
events. Report verified token pairs immediately after commit, before refreshing watches.
Check which pairs are still in use when the new list arrives or the catalog reconnects.
This includes songs selected from the old list while the move was in progress. Restore a
connection-local alias only if the original token is absent and the retained token still
exists. Discard the pairs when the player session ends.

## Tag editing

The [tag adapter](../../lib/features/tags/adapters/local_tag_editor.dart) reads semantic
fields through the existing parser and preserves untouched ID3 frames and FLAC metadata
blocks. The bundled [ID3 writer](../../third_party/audio_metadata_reader/lib/src/writers/id3v4_writer.dart)
and [FLAC writer](../../third_party/audio_metadata_reader/lib/src/writers/flac_writer.dart)
reconstruct metadata from modeled fields. The ID3 writer also changes the tag version.
The separate edit path retains private data and streams the audio through bounded buffers.

Admit ordinary local MP3 files with ID3v2.3, ID3v2.4 or no tags, and native FLAC files.
Keep unsupported layouts, unsafe links, read-only files and placeholders out of the writer.
Limit a source to 2 GiB, the header to 16 MiB and 4,096 fields, and replacement artwork to a
single JPEG or PNG frame within 8 MiB and 4096 × 4096 pixels.

A draft identifies a catalog token, path, file identity and header revision. The worker
serializes saves with scans. Recheck each revision under a Windows writer lease and pin
the source against renames during staging. Verify the requested fields and compare the
audio byte for byte before calling [ReplaceFileW](https://learn.microsoft.com/en-us/windows/win32/api/winbase/nf-winbase-replacefilew)
on the same volume. Remove the recovery copy only after checking the installed identity.
A failed catalog refresh after replacement requires a rescan. Do not write that file twice.

On Linux and macOS, hold a nonblocking advisory lock, verify the open inode,
link count and change time, and exchange both names atomically on the source
volume. The replacement retains mode and group. Reject unsupported metadata
on Linux, including extended attributes. On macOS copy ACLs and extended
attributes before exchange. A failed exchange keeps the source intact.
Remove the displaced original only after checking its identity and the installed file.

Publish the refreshed track and playback cursor together. Stopping a batch finishes the
current file and retains unsaved edits with their original numbering. A future metadata
library must pass the same preservation, locking, concurrent-change and failure checks
before replacing this adapter.

## Validation and replacement

Use redistributable fixtures for Unicode metadata, container support, source preservation, corrupt
lengths, artwork selection/dimensions and parser budgets. Exercise the actual SQLite worker for
stable IDs, interruption, cancellation, unavailable roots and complete snapshots. Test application
recovery and keyboard/focus behavior through their public operations.

The [R1 acceptance record](../acceptance/r1-library-foundation.md) records integrated Windows checks.
Replacing inspection or storage preserves the product contracts and durable IDs.
