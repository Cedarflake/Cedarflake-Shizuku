# Playback stability checks

These checks cover [playback and recovery](../plans/r9-reliability-and-release.md#playback-and-recovery)
on Windows x64 with the [pinned SDK](../../.fvmrc). The [queue and handoff checks](https://github.com/Cedarflake/Cedarflake-Shizuku/pull/17)
use `v0.1.0-alpha.4` as their comparison baseline. The [output and persistence checks](https://github.com/Cedarflake/Cedarflake-Shizuku/pull/18)
extend that coverage. Use fixtures and an isolated catalog.

## Selection and command order

Reproduce races by holding a backend acknowledgment until the competing command
has arrived. Inspect both the order of backend calls and the state seen by
listeners. Equal final positions can conceal a delayed pause or a missed end.

| Boundary | Retained checks |
| --- | --- |
| [Queue](../../test/features/playback/application/playback_session_test.dart) | Previous keeps its direction after a missing visit. Known offline ranges skip without opening each file. A reconnected source is eligible again. |
| [Handoff](../../test/features/playback/application/playback_handoff_test.dart) | The audible pivot commits priority and history once for duplicates. Interrupting a replacement by seeking or removing its target preserves the edited order, except for temporary playback. |
| [Commands](../../test/features/playback/application/playback_controller_test.dart) | Pause and mute take precedence. Nonzero volume changes yield to a pending seek. Listeners receive a confirmed seek before a later write. Reentrant shutdown closes once. |
| [Output](../../test/features/playback/application/playback_output_test.dart) | Deliver output failure before and after an endpoint change, including during open. Retry once on the replacement. A paused read failure preserves the requested time and never starts the next song. |
| [Calibration](../../test/features/playback/application/wave_sync_controller_test.dart) | Close the preview with and without a concurrent pause or shutdown. Only an uninterrupted dismissal may resume the suspended song. |
| [Checkpoints](../../test/features/playback/application/playback_recovery_test.dart) | Reject a queue write during pause. Recover without further input. Preserve the latest position when closing during a slow write. |
| [History](../../test/features/playback/application/listening_history_test.dart) | Reject the first delivery while a second event arrives. Check ordering and bounded retries. Reconnect and close with a retry pending. |
| [Folder moves](../../test/features/library/adapters/catalog_membership_test.dart) | Reconnect after merging a playlist copy. Save repeated occurrences and history from the live queue. A new session reads the canonical tokens and ignores the obsolete ones. |
| [Library](../../test/app/library_playback_test.dart) | Refresh a stale selection before starting, appending or inserting it. Use current paths and preserve duplicates. Reject overflow as a unit. |
| [Retry](../../test/features/playback/presentation/playback_feedback_test.dart) | Fail a collection read and the audio output in both orders. The transport retries the current song at its stored position. The new collection notice can retry its own load. |
| [Close](../../test/app/bootstrap/library_session_test.dart) | Issue Next, Clear and Seek as retirement begins. The saved cursor and queue must match the last accepted edit. |
| [Restart](../../test/features/updates/application/app_updates_test.dart) | Concurrent commits join. A failed commit can retry. A failed native close cannot issue a second successful update marker. |
| [Media keys](../../test/features/playback/application/system_media_binding_test.dart) | Pause twice while opening. Check silence until Play, including a Play received before the open completes. Distinguish transient errors from unsupported media sessions. |
| [Taskbar](../../test/app/desktop/taskbar_buttons_test.dart) | Fail submission, restore the batch in Explorer, then replace the song. Only enabled actions from the current batch can run. |

The following local comparisons used disposable drivers alongside the retained
tests. Counts describe sampled operations and cases.

- With ordinary, prepared and mixing test backends, replay 1,200 operations per
  seed (3, 16, 290, 789 and 1501). Include reorder, removal, clear, repeat,
  shuffle, repeated paths, previous, seek and rejected preparation. All 18,000
  observations matched the baseline for the live order, selection, transport
  and prepared occurrence. In 226 observations after an interrupted mix, the
  repaired session also produced a checkpoint for the detached song where
  Alpha 4 returned none. All other checkpoint fields matched when present.
- For playing and paused starts, hold seek, volume, transport or rate. For each
  hold apply 196 two-command and 280 three-command sequences. All 3,808 settled
  states matched the baseline. The command-order tests above separately protect
  notifications and output behavior during a hold.
- Migrate an isolated SQLite fixture with 4,096 synthetic track rows. Save
  100,000 queue occurrences after shuffle, reorder and two priority inserts.
  One extra entry was rejected with the order intact. All occurrence IDs,
  catalog keys, paths, base order, history, priority and the 29.321 s paused
  position survived reopen without creating a decoder. Both SQLite integrity
  and foreign-key checks passed.

For offline navigation, vary five adjacent entries independently between playable,
already offline and missing at open. Exercise Next, Previous and end of track.
All 729 cases matched the expected occurrence and skip count. 633 reached a
playable song and 96 stopped when the range was exhausted.

## View invalidation

Use the production widget tree with a test backend, 150 songs and the queue
open at 1480 × 860 logical pixels. Count dirty widget builds with
`debugOnRebuildDirtyWidget` over 60 updates, one per 16 ms test frame.
The comparison isolates the subscription change. These counts measure widget
work, not rendering time or monitor refresh rate.

| Input | Before | After |
| --- | ---: | ---: |
| Volume during playback | 29,400 | 2,968 |
| Volume while paused | 29,400 | 2,760 |
| Playback clock | 1,440 | 1,440 |

Volume changes still reached the slider. They no longer rebuilt the artwork,
transport or seek track in this check. The progress view received all 60 clock
updates. Keep the signal assertions in the command suite independent of these
machine-specific totals.

## Native Windows checks

Run the [hosted desktop suites](../development/verification.md#windows-accessibility)
with timed null audio. All ten cases passed, including import, playlist and tag
round trips, navigation, window restoration and native accessibility traversal.
The six native playback cases include repeated queue entries, crossfade across
a rate change and paused restoration. The [interactive desktop case](../../integration_test/desktop_flow_test.dart)
passed separately with a fake audio backend. It posts thumbnail commands to
the native test window after Explorer accepts the toolbar and checks all four
actions, paused system media, tray and window form changes.

### Interrupted playback and recovery

Use the Release playback adapter with timed null output, generated WAVs and
fresh SQLite catalogs. Times below are local samples.

- Near the end of A in a seven-second pair, seek to 1.750 s during a volume
  drag. Delay volume acknowledgments by 45 ms without stopping the playback
  clock. Before repair, four delayed trials advanced to B without issuing the
  seek. Two direct and two mixed repetitions on the repaired path issued it
  at 46–47 ms and stayed on A. Both zero-delay controls stayed on A.
- Replace A/B with C/D during a four-second crossfade. Before D takes over,
  seek on A and insert B or remove D. Previously all six interrupted trials
  restored A/B. All six now restore the edited order, song and paused position.
  Normal handoff, Clear, direct replacement and natural completion also
  preserved the expected order and position on paused reopen.
- Repeat 16 navigation cases in four independent processes. All 64 reached
  the intended song. With 100 known offline entries between playable songs,
  backend creations fell from 101 to one. Time to at least 50 ms of reported
  playback was 123–132 ms direct and 123–172 ms mixed.
- Alternate fresh processes with and without the playback client's redundant
  device-list observation. Four trials per configuration reached at least
  50 ms of progress in 239–300 ms with it and 132–143 ms without it.
  The Windows endpoint monitor still observes device changes.
- Inject transient and unsupported errors at Windows media session creation.
  Verify the native channel reports each failure and releases ownership.
  Fail toolbar submission, then simulate Explorer recreation and a second
  failure. Only clicks on enabled slots of the published batch may dispatch.
  These failures were exercised in isolated native probes.
- In eight direct and mixed playback cases, inject the device change before
  or after the output error, during open or during playback. The replacement
  preserved the active queue entry and seek target. In a separate sequence
  of 12 replacements per mode with seeks, rate changes and pauses, all 24
  retained the active entry. All 26 mpv backends closed exactly once.
- Reject SQLite checkpoint writes during pause, further edits, temporary
  playback, reconnection and shutdown. All five cases preserved the prior
  transaction and recovered the latest queue and position once writes resumed.
  Six folder rebind cases, including a 4,150-entry synthetic queue, each
  exercised two reconnects and a cold reopen. Queue identity, paused position,
  database integrity and foreign keys passed.

### Embedded cover memory

Run the production tempo analyzer without a window or system media. Use two
FLAC files with identical audio packets, one with an embedded image and one
without. In a single process, alternate the files twice, starting without
artwork. For each pass, analyze 80 distinct 12-second windows at two-second
intervals. Await each result and sample process private bytes every ten windows.
Compare the two passes with artwork after warmup. A leak proportional to the
compressed image size can be missed by a run with untagged WAV files.

On Windows x64, a 120 BPM test signal with a 675,505-byte PNG gave these
private memory readings at the end of each pass in the Flutter test runner.
All 320 estimates in each run were within 3 BPM of the source.

| Pass | `2275077` | [Skip the duplicate read](../../third_party/mpv_audio_kit/SHIZUKU_PATCH.md#embedded-covers-on-desktop) |
| --- | ---: | ---: |
| 1. No cover | 155.34 MiB | 143.83 MiB |
| 2. With cover | 210.15 MiB | 155.59 MiB |
| 3. No cover | 202.19 MiB | 147.84 MiB |
| 4. With cover | 261.99 MiB | 159.85 MiB |

Also play the tagged track with timed null output. Open and leave Now Playing,
then switch between tagged and untagged tracks. Check that artwork follows the
track in the UI and media session, and that timeline updates do not resend it.

### Extended run

For the extended pass, build the production library session and mpv adapter in
Release mode with timed null output, volume zero and a fresh data directory.
Use eight generated mono and stereo clips of six to nine seconds at 44.1 and
48 kHz, plus 80 short files for catalog activity. Queue 4,096 occurrences.
Begin in direct playback and enable two-second crossfade halfway through.
Count actual mixed output separately from the saved crossfade preference.
During playback, refresh and search the catalog, rescan, reorder future entries,
vary speed and pitch correction, select tracks and seek while paused. Check the
entire restored order, history, current occurrence and media position. Compare
resource counts within each mode and after retirement. Inspect SQLite integrity
and foreign keys.

The initial 122-minute Release run recorded in `4bcfc54` observed 1,436 automatic
advances, 31 manual selections, 41 paused seeks, 48 queue reorders and 183 catalog
refresh and search cycles. The resource ranges use 57 one-minute samples per
mode after five minutes of warmup. Advance counts include warmup.

| Output | Automatic advances | Handles | Resident memory (MiB) |
| --- | ---: | ---: | ---: |
| Direct | 629 | 1,166–1,183 | 72.0–157.6 |
| Mixed | 807 | 1,173–1,201 | 77.4–93.4 |

All 18 playback backends closed before the next one opened or the session
ended. Both reopens restored all 4,096 occurrences in order, the same history
and the same active occurrence paused at 1.570 s without opening a decoder.
The process returned to 612 handles after each of the three session shutdowns.
SQLite integrity and foreign-key checks passed.

A second 122-minute run during the queue and handoff review recorded 628 direct and
808 mixed automatic advances. All 19 backends closed, with at most one live
at a time. Both reopens again restored the 4,096-entry queue paused at 1.570 s.

## Qualification limits

The endurance measurements cover Windows with timed null output only.
See the [R9 qualification record](r9-reliability-and-release.md) for catalog
migration, installed upgrade paths and the platform limits of hosted checks.
The [roadmap](../roadmap.md#execution-state) owns the freeze.
