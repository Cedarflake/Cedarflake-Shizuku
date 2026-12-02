# Cedarflake Shizuku Roadmap

Status: canonical delivery plan

## Execution state

Functional scope and stage order are recorded. Application implementation has not started;
R0 through R15 remain planned. The current planning task is interface specification.
Application work starts with R0 dependency and platform validation.

This document owns stage order, dependencies and exit conditions. Its supporting owners are:

- [Product overview](product/overview.md): intended users, platform scope and product capabilities.
- [Application architecture](architecture/0001-flutter-application-boundaries.md): Dart ownership,
  feature boundaries and dependency direction.
- [Technology evaluation](plans/r0-technology-evaluation.md): candidates and their admission checks.
- [Verification workflow](development/verification.md): meaningful checks and execution rules.

## Delivery sequence

Each stage includes application integration, presentation wiring, failure handling and the relevant
verification. Exit conditions apply to the integrated implementation, including resource retirement.

| Stage | Delivery | Exit condition |
| --- | --- | --- |
| R0 | Technology validation | Bounded probes establish the playback, processing, transition, device and Windows filesystem capabilities needed by later stages. Select the SDK and admitted dependencies, record packaging constraints, and establish measurable performance budgets. |
| R1 | Application and library foundation | Composition and the import entrypoint connect source registration, metadata/artwork inspection and persistence. Scan progress, per-file failures, cancellation and retained checkpoints are integrated. Source files remain in place. |
| R2 | Basic playback | The backend adapter implements play, pause, seek and independent volume. Loading, invalid media and output failures produce explicit session states and recovery operations without blocking the UI isolate. |
| R3 | Playback session | One owner controls queue edits, play-next, previous/next navigation, shuffle and repeat. Rapid or superseded commands cannot restore stale playback state. |
| R4 | Browsing and search | Tracks, albums, artists, genres and folders support browsing, sorting and immediate search over the library, with bounded queries and rendering. |
| R5 | Library synchronization | Dart scan and synchronization workflows adapt the Ame reference. Adds, edits, removals, identity-proven moves, unavailable roots and interrupted updates converge while preserving established track identities. |
| R6 | State restoration | Queue, current track, position, volume, window state and available settings have defined persistence and interruption-recovery behavior. Unavailable sources retain session references and support retry or source rebinding. |
| R7 | Personal music management | Favorites, playlists, M3U/M3U8 exchange, history and play counts are integrated through application and persistence operations. Track references survive library updates. |
| R8 | Audio transitions | Gapless album playback, configurable crossfade and rapid track changes work with the session and queue. Cancellation, seek and unavailable next tracks have verified outcomes. |
| R9 | Audio processing | ReplayGain/loudness handling, equalizer presets, preamp gain and clipping protection have defined processing order, persisted settings and verified application to playback. |
| R10 | Audio devices | Output selection, hot-plug, sample-rate adaptation and recovery work across admitted built-in, USB and Bluetooth output scenarios. |
| R11 | Lyrics | Embedded and local LRC lyrics support playback synchronization, manual scrolling, return to the current line and a saved timing offset. |
| R12 | Windows integration | System media controls, media keys, tray actions and window-close/exit behavior share the application session and retire their resources correctly. |
| R13 | Player forms and appearance | Regular, mini and fullscreen presentations share the same session. Theme, artwork-derived color, typography and lyric-style settings apply consistently, including keyboard and accessibility behavior. |
| R14 | Integrated reliability and compatibility | Large-library and long-playback scenarios meet the admitted budgets. Validate interruption, resource retirement, different displays/devices and clean Windows systems without a developer toolchain. |
| R15 | Release readiness | Installation, upgrade, uninstall, data migrations, diagnostics and dependency notices pass package-level checks. Prepare a versioned distributable and release notes; publication requires its own authorization. |

## Integration gates

| Through | Integrated scope |
| --- | --- |
| R4 | Catalog import, browsing/search queries and the playback session. |
| R7 | Source synchronization, session restoration and persistent personal collections. |
| R13 | Advanced audio, lyrics, Windows integration and all planned player presentations. |
| R15 | Versioned distribution with package, migration and compatibility evidence. |

## Dependencies across stages

- R0 checks R8-R10 feasibility before committing the playback integration. Those later stages own
  feature integration and its acceptance; backend capability gaps must be resolved during admission.
- R1 and R5 share a Dart-owned scan model informed by Ame. Adapt its lifecycle, identity,
  synchronization and recovery scenarios; adapt media inspection and persistence to music.
- R1-R4 include the regular-player presentation and its interaction contracts. R13 adds alternate
  forms and personalization on that foundation.
- R6 establishes restoration ownership. Every later feature adds its own durable settings and
  recovery checks when introduced.
- Performance, source-data safety, accessibility, cancellation and failure handling apply from
  each feature's first implementation. R14 qualifies their combined behavior across supported PCs.
- Define Windows versions and processor architectures during R0 admission. R14 and R15 use that
  matrix, including clean installations without the development environment.

## Scope control

The [product requirements](product/overview.md#scope-boundaries) define included and deferred
capabilities. Stage expansion requires an accepted scope change in that owner. Dependency admission
and reference-code evaluation do not independently expand functional scope.

## Maintenance

Keep priorities, dependencies and exit conditions here. Product requirements, technical decisions and
verification have separate owners under the [documentation standard](development/documentation.md).
Replace obsolete status; do not append commit lists, local environment records or debugging logs.
