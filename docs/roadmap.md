# Cedarflake Shizuku Roadmap

Status: canonical delivery plan

## Execution state

Feature development is frozen at [Alpha 4](../pubspec.yaml) while the
[playback stability work](plans/playback-stability.md) runs under R9. Preserve the
existing interaction, media, settings and catalog contracts. Limit changes to
behavior-preserving refactoring, regression coverage and verified defect repairs.
Review the results before lifting the freeze. A passing check does not start
another feature or release.

The regular-player interaction baseline is accepted. R0 engineering foundation, R1 library
foundation and R2 basic playback are complete. Their [R0](acceptance/r0-foundation.md),
[R1](acceptance/r1-library-foundation.md) and [R2](acceptance/r2-basic-playback.md)
acceptance records own the executed checks and qualification boundaries.
R3 playback-session implementation and its final desktop pointer review are complete;
[R3 acceptance](acceptance/r3-playback-session.md) owns the integrated exit evidence.
R4 regular listening and its final desktop qualification are complete;
[R4 acceptance](acceptance/r4-regular-listening.md) owns the qualification boundary.
R5 browsing, synchronization, scan issue recovery and read-only song information are complete.
R6 [personal collections, tag editing and session recovery](product/personal-library.md)
are complete. [R7 Windows controls and player forms](plans/r7-windows-player.md) is implemented.
Physical media-key and headset operation remain in the Windows integration review.
[R8 advanced audio](plans/r8-advanced-audio.md) remains open for physical output changes
and listening checks. Preparation for [R9 reliability and release](plans/r9-reliability-and-release.md)
includes a dedicated [Windows accessibility check](plans/r9-reliability-and-release.md#windows-accessibility-qualification)
alongside playback, recovery and library checks. The
[Linux and macOS work](plans/r9-reliability-and-release.md#linux-and-macos-desktop-work)
shares the desktop application and keeps separate platform qualification.
The [tempo-driven wave follow-up](plans/playback-tempo.md) extends the delivered per-track
estimate to local tempo and current-audio strength/activity without reopening R4.
These updates pass native continuous-playback and desktop interaction checks. The wider-range
BASS FX integration, native packaging, lifecycle, real-track playback motion, track-change
transitions and library-list interactions are qualified.
The [adaptive wave integration](architecture/0006-playback-tempo.md) is delivered:
live audio blends impulsive, elastic and sustained movement within each track using
the admitted FFT worker and existing Slider. Real-music comparisons and production
desktop seek, pause/resume, track replacement and narrow/wide interaction checks pass.
The theme-control follow-up brings System/Light/Dark selection and preference persistence forward
from R7; R4 integrates artwork-derived color and lyrics within its accepted scope.
The R2 desktop follow-up also delivers single-instance startup with external-file replacement;
broader Windows integration remains R7 and release qualification remains R9.
Advance only after the current stage's integrated exit conditions and
[stage review](development/verification.md#stage-exit-review) pass.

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

Each stage delivers an integrated user workflow, with presentation, recovery and resource retirement.
Keep detailed steps in the active stage plan. Start that plan with the existing capabilities to
reuse and any verified gaps, using the [capability registry](development/dependency-candidates.md).
A feature in this table is an integration outcome, not an instruction to implement its algorithms.
Qualify new dependencies only when their stage starts.

| Stage | Delivery | Exit condition |
| --- | --- | --- |
| R0 | Engineering foundation | Pin the SDK and current UI dependencies, establish the Windows runner, composition, shared theme/localization and custom window shell. Formatting, analysis, behavioral checks and a real Windows launch/close workflow pass; contributor and CI entrypoints exist. |
| R1 | Library foundation | Validate current metadata/storage/filesystem choices, then connect the import entrypoint to source registration, metadata/artwork inspection and persistence. Scan progress, per-file failures, cancellation and retained checkpoints are integrated. Source files remain in place. |
| R2 | Basic playback | The backend adapter implements play, pause, seek and independent volume. Loading, invalid media and output failures produce explicit session states and recovery operations without blocking the UI isolate. |
| R3 | Playback session | One owner controls queue edits, play-next, previous/next navigation, shuffle and repeat. Rapid or superseded commands cannot restore stale playback state. |
| R4 | Regular listening experience | The accepted immersive layout combines artwork, track information, MD3 artwork-derived colors and real local/embedded lyrics. Reuse Material components/color generation, metadata extraction and a suitable lyric component. Manual lyric browsing, automatic return, offsets, seek and narrow-window behavior work together. |
| R5 | Library browsing and synchronization | Tracks, albums, artists, genres and folders support sorting, search and automatic source updates. Extend the existing SQLite catalog and scanner, reuse filesystem notifications and adapt Ame's reconciliation behavior. Updates preserve identities and user choices; unavailable sources and interrupted scans recover. Support targeted retries and read-only song information. |
| R6 | Personal library, tag editing and restoration | Save explicitly edited tags to supported source files and refresh their library entries. Favorites, playlists, M3U/M3U8 exchange, history and play counts use the existing persistence boundary. Home provides continue listening, recently played and recently added music. Restore the queue, position, volume, window and settings after restart or interruption, including unavailable sources. |
| R7 | Windows and player forms | Integrate system media controls, media keys, configurable global shortcuts and a resident tray with the existing window adapter. Mini/fullscreen views and theme, typography and lyric-style options share the same session. Window close, exit and restoration remain consistent across entrypoints. |
| R8 | Advanced audio | Integrate pitch-preserving playback speed, backend gapless playback, output selection/recovery and audio filters, then qualify a supported crossfade path. Continuous albums, rapid switching, device changes, loudness handling, EQ, preamp and clipping protection work together. Settings persist and native resources retire correctly. |
| R9 | Reliability and release | Qualify large libraries, long playback, supported devices/displays and clean Windows systems. Build and verify Linux and macOS players with the same library, queue, playback and recovery behavior. Use one traceable Windows payload for MSI, portable ZIP and test MSIX. Qualify update checks, verified downloads, restart, recovery and uninstall. Register a stable Windows app identity. After both a clean install and an upgrade, verify that the Windows media panel shows the Shizuku name and app icon during playback and after restoring a paused session. Migrations, diagnostics and notices accompany the versioned distributable; publication requires its own authorization. |

## Dependencies and stage gates

- R0–R6 are complete. R7 reuses the restored queue, session commands and window placement.
- R4 uses the existing artwork cache and playback session. Color generation is a Material API
  integration within this stage. Lyrics use real media; choose the reusable parser/view before
  implementing any missing behavior.
- R5 extends the R1 library and R3 collection-selection path. R6 uses those stable identities
  for personal collections and Home. Windows entrypoints and alternate views share the existing
  session owner.
- Persist each feature's user choices when introduced, including R4 lyric offsets. R5 preserves
  those identities through proven moves, offline sources and rebinding. R6 integrates these
  choices with queue, progress and window recovery.
- R8 uses the admitted backend's native capabilities first. Its stage plan sequences transition,
  output and processing integration in bounded steps, and qualifies their interactions. Any
  playback-lifetime change preserves R3 session policy and R7 media controls.
- Performance, accessibility, source preservation and failure recovery apply in every stage.
  R9 consolidates qualification across the admitted desktop platforms and release package.
- Before advancing, complete the [stage review](development/verification.md#stage-exit-review)
  and resolve major experience or interaction defects. A larger roadmap stage still has a scoped
  implementation plan and incremental checks; it is not one unreviewed batch of changes.

## Scope control

The [product requirements](product/overview.md#scope-boundaries) define included and deferred
capabilities. Stage expansion requires an accepted scope change in that owner. Dependency admission
and reference-code evaluation do not independently expand functional scope.

## Maintenance

Keep priorities, dependencies and exit conditions here. Product requirements, technical decisions and
verification have separate owners under the [documentation standard](development/documentation.md).
Replace obsolete status; do not append commit lists, local environment records or debugging logs.
