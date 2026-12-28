# Cedarflake Shizuku Roadmap

## Execution state

**R9 is active.** The focus is daily reliability and release qualification across
Windows, Linux and macOS. R0–R6 are complete. R7 and R8 are implemented. Their
remaining hardware and listening checks are part of R9.

[Alpha 4](releases/v0.1.0-alpha.4.md) is the latest public release. It ships
Windows x64 MSI and portable ZIP, an unsigned Windows 11 test MSIX, Ubuntu
24.04 x64 DEB and Apple silicon DMG.

**Unreleased changes on `main`** improve queue handoffs, Windows media controls
and recovery after output changes, failed catalog writes and folder moves.
The [playback checks](acceptance/playback-stability.md) cover these changes.

**Feature development stays frozen at Alpha 4.** Preserve interaction, media,
settings and catalog contracts. Limit work to verified fixes, behavior-preserving
refactoring and regression checks. Review the results before lifting the freeze.
Publishing a release requires separate authorization.

## R9 priorities

The [completed checks](acceptance/r9-reliability-and-release.md) include a
50,000-track catalog migration, 100,000-entry queue restoration, extended
playback with timed null output, simulated device failures, Windows sandbox
upgrades and three-platform builds. Reuse these results for unchanged paths.

1. **Next — responsiveness during real file scans.** Measure search, scrolling
   and cancellation while importing a generated folder tree during playback.
   Verify that interrupted work resumes without losing library or queue state.
2. **Windows desktop and devices.** Check screen-reader speech and focus, monitor
   and scale changes, physical media and headset buttons, output disconnection
   and reconnection, and listening quality on the available hardware.
3. **Installed builds.** Check Windows identity and recovery on clean systems.
   Exercise Linux and macOS file access, audio, system controls and session
   restoration on the target desktops. Check upgrades and removal per platform.

The [R9 plan](plans/r9-reliability-and-release.md) gives the procedures. Record
results per environment so a missing device does not block independent checks.

## Delivery sequence

| Stage | Status | Integrated outcome and exit condition |
| --- | --- | --- |
| [R0 · Foundation](acceptance/r0-foundation.md) | Complete | The pinned Flutter toolchain, shared shell, theme and localization support a real Windows launch and clean exit. |
| [R1 · Import](acceptance/r1-library-foundation.md) | Complete | Import preserves source files and records metadata, artwork, progress, failures and restartable checkpoints. |
| [R2 · Playback](acceptance/r2-basic-playback.md) | Complete | Play, pause, seek and volume work through one backend owner. Invalid media and output failures have recovery paths. |
| [R3 · Session](acceptance/r3-playback-session.md) | Complete | Queue edits, play next, navigation, shuffle and repeat preserve the intended occurrence across competing commands. |
| [R4 · Listening](acceptance/r4-regular-listening.md) | Complete | Artwork colors, synchronized lyrics, manual browsing, offsets, seeking and the adaptive wave work together across window sizes. |
| [R5 · Library](product/interaction.md#browsing-and-import) | Complete | Browse and search songs, albums, artists, genres and folders. Sorting, synchronization, source recovery, scan retries and song information preserve user choices. |
| [R6 · Personal library](product/personal-library.md) | Complete | Home, favorites, playlists, M3U/M3U8 exchange, history, play counts and explicit tag edits share stable identities. Reopening restores settings, window, queue and paused position. |
| [R7 · Windows controls and player forms](plans/r7-windows-player.md) | Implemented | Tray, shortcuts and system media control one session across normal, mini and fullscreen views. Verify physical commands and restoration together in R9. |
| [R8 · Advanced audio](plans/r8-advanced-audio.md) | Implemented | Speed, pitch, gapless playback, crossfade, EQ, loudness, preamp and clipping protection share the playback path. Verify real device changes and listening quality in R9. |
| [R9 · Reliability and release](plans/r9-reliability-and-release.md) | Active | Close the remaining R7/R8 checks and verify responsiveness, endurance, accessibility, data recovery and the install, upgrade and removal paths on each target. |

## Dependencies and stage gates

- The [catalog](architecture/0003-local-library-storage.md) supplies stable identities
  for browsing, collections and restoration. All player forms, system commands and
  audio paths share the [playback session](architecture/0004-basic-playback.md).
- Keep feature scope in the [product requirements](product/overview.md#scope-boundaries)
  and [interaction specification](product/interaction.md). Check the
  [capability registry](development/dependency-candidates.md) before adding a dependency.
- Apply the [stage exit review](development/verification.md#stage-exit-review)
  before closing R9. Crashes, lost data, blocked controls, broken recovery and
  unverified required paths keep the stage open. Keep the evidence and remaining
  limits with the [document owners](development/documentation.md).
