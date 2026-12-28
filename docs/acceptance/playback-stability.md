# Playback stability checks

These checks cover the [R9 playback pass](../plans/playback-stability.md).
The comparison baseline is `v0.1.0-alpha.4` on Windows x64 with the
[pinned SDK](../../.fvmrc). Use fixtures and an isolated catalog.

## Selection and command order

Reproduce races by holding a backend acknowledgment until the competing command
has arrived. Inspect both the order of backend calls and the state seen by
listeners. Equal final positions can conceal a delayed pause or a missed end.

| Boundary | Retained checks |
| --- | --- |
| [Queue](../../test/features/playback/application/playback_session_test.dart) | A completed seek can advance despite a late write failure. Disposing the session releases catalog observation. |
| [Handoff](../../test/features/playback/application/playback_handoff_test.dart) | The audible pivot commits priority and history exactly once for duplicates. A change of output or mixing preference keeps the requested destination. |
| [Commands](../../test/features/playback/application/playback_controller_test.dart) | A pause precedes the next volume write. Mute applies before resume. A completed seek reaches listeners before a later write. Reentrant shutdown closes once. |
| [Output](../../test/features/playback/application/playback_output_test.dart) | Hold the old output open across pause, replacement, seek and resume. The replacement starts once at the latest target. |
| [Library](../../test/app/library_playback_test.dart) | Refresh a stale selection before starting, appending or inserting it. Use current paths and preserve duplicates. Reject overflow as a unit. |

The following local comparisons used disposable drivers alongside the retained
tests. Counts describe sampled operations and cases.

- With ordinary, prepared and mixing test backends, replay 1,200 operations per
  seed (3, 16, 290, 789 and 1501). Include reorder, removal, clear, repeat,
  shuffle, repeated paths, previous, seek and rejected preparation. All 18,000
  serialized observations matched the baseline, including cursor, history,
  priority, source, playback position and prepared occurrence.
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
The six native playback cases passed again after the command ordering changes.
These include repeated queue entries, crossfade across a rate change and paused
restoration.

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

The 122-minute Release run observed 1,436 automatic advances in the expected
order, 31 manual selections, 41 paused seeks, 48 queue reorders and 183 catalog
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

## Qualification limits

The [desktop Quality run](https://github.com/Cedarflake/Cedarflake-Shizuku/actions/runs/52243791570)
passed on Windows, Linux and macOS. The endurance measurements above cover
Windows with timed null output only.

Real output routing, listening quality, assistive speech, installed builds and
other platforms retain their [separate R9 checks](../plans/r9-reliability-and-release.md).
The [roadmap](../roadmap.md#execution-state) owns the freeze.
