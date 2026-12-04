# Cedarflake Shizuku Roadmap

Status: canonical delivery plan

## Execution state

The regular-player interaction baseline is accepted. R0 engineering foundation, R1 library
foundation and R2 basic playback are complete. Their [R0](acceptance/r0-foundation.md),
[R1](acceptance/r1-library-foundation.md) and [R2](acceptance/r2-basic-playback.md)
acceptance records own the executed checks and qualification boundaries.
R3 playback-session implementation and core verification are delivered. Its final desktop
pointer review remains open in [R3 acceptance](acceptance/r3-playback-session.md), with the
[scoped plan](plans/r3-playback-session.md) retained until exit. R4 through R15 remain planned. The R2 desktop follow-up also delivers single-instance startup
with external-file replacement; broader Windows integration and installer file associations
retain their R12 and R15 stages.
Advance only after the current stage's integrated exit
conditions and [stage review](development/verification.md#stage-exit-review) pass.

This document owns stage order, dependencies and exit conditions. Its supporting owners are:

- [Product overview](product/overview.md): intended users, platform scope and product capabilities.
- [Interaction specification](product/interaction.md): navigation, now-playing layout and lyric behavior.
- [Application architecture](architecture/0001-flutter-application-boundaries.md): Dart ownership,
  feature boundaries and dependency direction.
- [R0 acceptance](acceptance/r0-foundation.md): delivered engineering-foundation checks.
- [R1 acceptance](acceptance/r1-library-foundation.md): delivered library and recovery checks.
- [R2 acceptance](acceptance/r2-basic-playback.md): delivered playback, navigation and retirement checks.
- [Dependency candidates](development/dependency-candidates.md): options evaluated when their stage starts.
- [Verification workflow](development/verification.md): meaningful checks and execution rules.

## Delivery sequence

Each stage includes application integration, presentation wiring, failure handling and the relevant
verification. Exit conditions apply to the integrated implementation, including resource retirement.

| Stage | Delivery | Exit condition |
| --- | --- | --- |
| R0 | Engineering foundation | Pin the SDK and current UI dependencies, establish the Windows runner, composition, shared theme/localization and custom window shell. Formatting, analysis, behavioral checks and a real Windows launch/close workflow pass; contributor and CI entrypoints exist. |
| R1 | Library foundation | Validate current metadata/storage/filesystem choices, then connect the import entrypoint to source registration, metadata/artwork inspection and persistence. Scan progress, per-file failures, cancellation and retained checkpoints are integrated. Source files remain in place. |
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

- Each stage validates the dependencies and native capabilities needed for its own complete
  workflow. R2 admits basic playback; R8-R10 validate transitions, processing and device management
  when implemented. Keep replacement boundaries explicit so later findings can change an adapter.
- R1 and R5 share a Dart-owned scan model informed by Ame. Adapt its lifecycle, identity,
  synchronization and recovery scenarios; adapt media inspection and persistence to music.
- R1-R4 include the regular-player presentation and its interaction contracts. R13 adds alternate
  forms and personalization on that foundation.
- R6 establishes restoration ownership. Every later feature adds its own durable settings and
  recovery checks when introduced.
- Performance, source-data safety, accessibility, cancellation and failure handling apply from
  each feature's first implementation. R14 qualifies their combined behavior across supported PCs.
- Define the initial Windows versions and processor architectures during R0. R14 and R15 use that
  matrix, including clean installations without the development environment.

## Scope control

The [product requirements](product/overview.md#scope-boundaries) define included and deferred
capabilities. Stage expansion requires an accepted scope change in that owner. Dependency admission
and reference-code evaluation do not independently expand functional scope.

## Maintenance

Keep priorities, dependencies and exit conditions here. Product requirements, technical decisions and
verification have separate owners under the [documentation standard](development/documentation.md).
Replace obsolete status; do not append commit lists, local environment records or debugging logs.
