# R9 qualification evidence

The [roadmap](../roadmap.md#execution-state) owns stage status. The
[R9 plan](../plans/r9-reliability-and-release.md) describes the checks.
Each result below applies to the stated build and environment.

## Catalog and playback

- **Catalog migration.** An isolated SQLite catalog with 50,000 generated
  tracks migrated from schema 5 to 6. Track IDs and tokens remained distinct.
  Browsing and search passed twice. Saving 100,000 queue entries, updating
  only the cursor and reopening preserved the order, cursor and history.
  Integrity and foreign-key checks passed. These rows were inserted directly,
  so the run did not measure filesystem scan latency.
- **Playback under load.** The [Windows Release runs](playback-stability.md#extended-run)
  combined direct and mixed playback with library activity and paused restoration.
  [Interruption tests](playback-stability.md#interrupted-playback-and-recovery)
  cover changes in output, delayed commands and failed writes. Device events
  were injected. The decoder ran with timed null output.
- **Windows controls.** The [desktop checks](playback-stability.md#native-windows-checks)
  exercised the native accessibility tree, tray, taskbar actions and paused
  media session. A separate Bluetooth check identified the connected headset
  and excluded four speaker or virtual outputs from the calibration prompt.
  Physical buttons, routing during a real disconnect and spoken feedback
  require the corresponding hardware or assistive technology.

### Large folder imports during playback

The Windows x64 Release check used Flutter 3.50.3, a 1582 × 853 physical
pixel viewport at 125% scaling and isolated catalogs on a local NTFS volume.
Starting with 2,408 files, the library imported 12,000 more through the
folder button. A test callback supplied the selected path. The tree included
3,000 files in one directory, nested folders, repeated names, artwork, raw
AAC and invalid MP3 files. The 4,096-entry queue repeated generated WAV
files through the production player with timed null output.

The same search, wheel and queue actions ran before and during the direct
playback import. Times start at a text controller edit or Flutter pointer
event and end at the first frame with the matching row, changed scroll
offset or queue list. Search includes the 85 ms debounce. These timings
exclude OS input dispatch and display latency. The 95th percentile uses
nearest rank, so for six observations it is the maximum.

| Operation | Before scan, median | During scan, median | During scan, 95th percentile | Samples before / during |
| --- | ---: | ---: | ---: | ---: |
| Search | 99 ms | 100 ms | 107 ms | 6 / 112 |
| Scroll results | 5.5 ms | 5 ms | 9 ms | 36 / 672 |
| Open queue | 21 ms | 27 ms | 62 ms | 6 / 6 |
| Scroll queue | 5 ms | 5.5 ms | 10 ms | 6 / 6 |

The direct import took 97 seconds. Three pause, seek and resume sequences
retained the current queue entry. The player advanced through seven natural
transitions. Of 16,556 frames during import, 134 exceeded 16.67 ms total
span and nine exceeded 33.33 ms. The longest was 38.5 ms. Startup and
warm-up are excluded.

#### Directory traversal and recovery

The [scanner checks](../../test/features/library/adapters/source_scan_test.dart)
cover cancellation on both sides of the directory checkpoint and during
the final pass. Pausing partway through a root listing, moving two files
out and replacing one with a folder kept both old song IDs marked missing
and found the nested song on resume. Cancelling an issue retry during
cover eviction refreshed the artwork reference and kept the issue available.

A separate SQLite fixture started with 50,000 stale children under a
pending root. Stopping during cleanup preserved the root and the other
folder's pending work. Resuming indexed the one file present on disk,
retained the other folder's work and passed integrity and foreign-key checks.

In a separate three-run comparison against `14d0baf`, the
median time to enqueue the 3,000 paths fell from 1,837 to 94 ms. SQLite
commits up to that checkpoint fell from 3,008 to 55. This excludes file
inspection and decoding.

In the checkpoint-only comparison, Stop took 88 ms to settle after 1,266
entries. Resuming with two-second crossfades completed 197 searches, 1,182
wheel events and 12 natural transitions. The final check previously left at
least 9.5 seconds between updates. The revised window showed 136 updates
with at most 216 ms between them, without increasing the saved visit count.

A separate run exited the test process mid-scan without closing the library.
Reopening restored the queue paused at 3.210 seconds. Automatic recovery
finished while the mixer advanced seven times. All three routes matched the
baseline uninterrupted import by path, file identity, metadata, artwork
key, issue code and favorites. Of 14,408 inputs, 14,334 were indexed,
including 232 AAC files with metadata issues. The other 74 remained in
scan issues only. Each final reopen retained the 2,408 starting track IDs
and tokens, playlist, ordered queue entries, current entry and saved position.
Integrity and foreign-key checks passed with no remaining scan work.

#### 50,000 indexed songs

Adding another 35,666 generated WAV files brought the total to 50,074
files and 50,000 songs. Two independent imports matched by path, physical
file key, metadata, artwork key and issue code. Both kept the original
14,334 song identities. SHA-256 checks matched for all source files.

The second run stopped at 22,837 songs and resumed with the same 4,096
queue entries. The last pass included 551 searches, 3,306 list scrolls,
35 queue openings, 21 pause/seek/resume sequences and 47 automatic
transitions with crossfade. The 95th percentiles for search, scrolling and
queue opening were 192, 19 and 61 ms. The longest interval between position
updates within a playing track was 121 ms.

Four of 68,862 frames exceeded 50 ms during that pass. The longest was
70.1 ms. Three fell within 100 ms of a wheel event. None fell within 300 ms
of publishing the final catalog. The earlier large run had no frames above
50 ms. Retain this case for repeat checks under load.

Three further runs per build stopped a rescan of an unchanged 50,000-song
catalog. Stop acknowledged the input within 1 ms in all six runs. Reusing
the ordered list reduced time from input to a settled list from 379–393 ms
(median 389 ms) to 19–43 ms (median 22 ms). A separate worker measurement
put a warmed full catalog read and sort at 276 ms, compared with 0.08 ms
for a progress update that reused the list. The scanner tests also check
that changes to artwork references and source availability refresh the list.

#### Decoder and playback clock

Separate decoder comparisons used identical WAV data in folders containing
100 and 8,400 files. With automatic external cover discovery disabled, median
probe time in the larger folder fell from 20.37 to 1.19 ms. In the smaller
folder it fell from 2.13 to 1.19 ms. Each condition used 150 checks after
warm-up. The mixed decoder's median time to the first PCM block in the
larger folder fell from 46.03 to 30.19 ms across 25 opens per condition.
Decoded bytes matched for 52 WAV files and one tagged FLAC.

Position notifications around a direct handoff could be about half a
second apart even without scanning. With matching sequences of 13-,
14- and 15-second clips, the first positive position after each of four
transitions at a fixed 44.1 kHz was within 12 ms of the expected wall
clock without scanning. During a larger import, eight transitions at that
rate stayed within 2 ms. Alternating 44.1 and 48 kHz without scanning
accumulated 113 ms of drift over four transitions. Check transitions by
ear on a real device. Timed null output measures the playback clock only.

## Windows upgrades

The [Windows upgrade checks](../development/verification.md#windows-upgrade-checks)
used isolated Windows Sandbox guests during Alpha 2 qualification. Only the
portable baseline came from an original Alpha 1 release. The MSI and unsigned
MSIX upgrade baselines were test fixtures.

| Route | Observed result |
| --- | --- |
| Portable ZIP | Manual migration preserved a two-song queue, the second song paused at 17 seconds, a favorite and a playlist. The in-app update restarted with the expected build hash. A corrupt download was rejected before exit. A failed replacement reopened the prior build with its session. |
| MSI | Install, upgrade, launch, downgrade refusal and removal passed. The catalog digest matched before and after upgrade. |
| Unsigned MSIX | Install, upgrade, launch, downgrade refusal and removal passed with the x64 Visual C++ runtime installed in the guest. Adding the runtime to the test process's search path alone did not allow packaged launch. |

These runs covered package replacement and recovery. They did not verify
the name and icon shown by Windows during playback and after paused restore
on both Windows 10 and 11. The unsigned test package has its own identity.

## Desktop builds

[Alpha 4](../releases/v0.1.0-alpha.4.md) shipped packages for all three desktop
targets. The [post-Alpha 4 Quality run](https://github.com/Cedarflake/Cedarflake-Shizuku/actions/runs/52347611160)
passed the Windows, Ubuntu x64 and Apple silicon macOS jobs. Windows built its
installer and portable packages and checked the unsigned test package separately.
Linux and macOS ran native audio and catalog tests, exercised playback and
restoration with timed null output, launched with a fresh catalog and checked
the DEB and DMG respectively. The [desktop checks](../development/verification.md#linux-and-macos)
distinguish these results from installed use on the target machines.
