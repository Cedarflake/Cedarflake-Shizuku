# ADR 0003: Local library storage and inspection

- Status: Accepted
- Date: 2026-12-03

## Context and decision

Library import needs persistent identity, bounded background inspection and recovery without changing
source media. Use a Dart-owned local catalog capability through `LibraryGateway`; presentation
consumes typed source, track and issue summaries. `LibraryController` owns user operations and
shutdown. The gateway's isolated worker owns file traversal, parser execution, its SQLite connection
and transactional publication. Keep playback and later session policy outside this worker.

| Dependency | Selected version | License | Responsibility |
| --- | --- | --- | --- |
| `audio_metadata_reader` | 1.8.1 with the documented local Buffer patch | MIT | Read-only music tags, duration and embedded images |
| `image` | 4.13.1 | MIT | Bounded first-frame decoding and preview encoding in the library worker |
| `sqlite3` | 3.9.2 | MIT wrapper; SQLite public domain | Catalog and retained scan work |
| `file_selector` | 1.1.0 | BSD-3-Clause | Native folder selection |
| `path_provider` | 2.1.6 | BSD-3-Clause | Default application storage |
| `path` | 1.9.1 | BSD-3-Clause | Platform paths |
| `ffi` | 2.2.0 | BSD-3-Clause | Read Windows file attributes without hydrating cloud files |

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
  worker before releasing the lock; failed startup also releases it. Newer schemas are refused
  with a distinct startup failure and are not rewritten.
- One import runs at a time. Durable work is held in SQLite. Publish the complete ordered
  track metadata snapshot on catalog changes and reuse it for playback. Rows and artwork load
  on demand. Progress-only updates reuse the previous track list.
  Each of the up to 128 sources reports whether it has issues. Fetch up to 100 details on demand
  for the selected source. Progress publication is throttled.
- Publication writes track metadata and retires the work item in one transaction. Artwork I/O
  completes before that transaction. Re-import preserves track IDs and skips unchanged files
  without known inspection issues. A successful retry replaces the previous issue atomically.
  Database failures retain current work and fail the scan instead of becoming file warnings.
- Stop and shutdown join active work before retiring the worker and database. Interrupted or
  unavailable sources retain their catalog and work; unavailable sources are not reported complete.
- Reparse points and offline/recall placeholders are skipped. Root overlap is rejected. Source files
  are opened for reading only, and no tag-writing API is exposed.
- Derived artwork is stored separately, with 256 MiB and 4,096-file limits enforced before each
  write, including the temporary file. Initialization removes orphaned and partial files;
  cancellation does not postpone the budget. Eviction clears derived references and marks their
  artwork revision for rebuilding on the next scan, while retaining track metadata.
  A cover write failure reports an inspection issue and still publishes the track.
  The adapter retains at most
  8 MiB per image and admits PNG/JPEG headers within 4096 × 4096 and 16 Mi pixels. Other artwork
  retains the track with an inspection warning and the default image.
  The worker uses image 4.13.1's pixel-bounded PNG/JPEG decoders and decodes only the first frame.
  Cached previews have a longest edge of at most 512 pixels and an encoded limit of 256 KiB;
  oversize encodings retry at 256 and 128 pixels. PNG retains transparency, and JPEG uses quality 85.
  The current track's listening reader independently reads the original embedded artwork, so
  preview sizing does not reduce now-playing artwork or theme-color quality.
- Catalog version 2 gives issues the same normalized path identity as tracks while retaining
  original paths for display. The transactional version-1 migration copies bounded batches and
  collapses duplicate path identities deterministically. Version 3 adds an artwork revision:
  old entries are re-inspected on their next scan, including previously evicted images. An inspected
  file without artwork keeps the current revision and does not require repeated metadata reads.
  A missing preview is also repaired on rescan. Version 4 queues prior inspection issues by
  source and normalized path. Each completed check retires its pending entry in the same
  transaction. Inaccessible files keep the issue for a manual rescan. Interrupted checks resume
  on the next open. A null duration marker schedules older MP3 and WAV files for inspection on
  their next manual rescan. Newer schemas are refused without mutation.
- The worker probes local audio with the bundled decoder and a silent output. Windows ACM
  handles IMA ADPCM WAV. On MP3 metadata errors, a bounded ID3v1 recovery reads the last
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
removal condition. This avoids implementing separate format parsers in the application.

## Validation and replacement

Use redistributable fixtures for Unicode metadata, container support, source preservation, corrupt
lengths, artwork selection/dimensions and parser budgets. Exercise the actual SQLite worker for
stable IDs, interruption, cancellation, unavailable roots and bounded result pages. Test application
recovery and keyboard/focus behavior through their public operations.

The [R1 acceptance record](../acceptance/r1-library-foundation.md) records integrated Windows checks.
Replacing inspection or storage preserves the product contracts and durable IDs. Expand scanning
policy through an application coordinator when R5 adds reconciliation and automatic synchronization;
do not mix that new policy into presentation or playback.
