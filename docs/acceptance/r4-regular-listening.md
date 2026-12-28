# R4 regular listening acceptance

- Date: 2026-12-10
- Result: complete
- Toolchain: pinned Flutter SDK and locked dependencies

## Verified behavior

The [listening boundary](../architecture/0005-listening-presentation.md) owns resource and
presentation decisions. The [interaction specification](../product/interaction.md#now-playing)
owns the accepted experience.

| Check | Observed result |
| --- | --- |
| Media details | Real embedded lyrics and same-basename LRC precedence passed with repository fixtures. Oversized sidecars are bounded; absent and unreadable lyrics remain distinct. Source bytes were unchanged. |
| Request lifetime | Coalesced track replacement, stale read rejection and retirement passed. Returning to an in-flight cover reuses that extraction; stale colors cannot replace the current selection. |
| Desktop lyric input | Seven lyric checks passed after integrating wheel easing, mouse dragging and keyboard-only focus cues: gradual/reversed wheel movement, edge reversal, line taps during motion, post-release drag motion, renewed five-second return and retirement. |
| Lyrics | Offset-adjusted keyboard seek, renewed five-second follow deadline, hidden-view detachment and untimed scrolling passed. Offset-save rejection retains the active value and can be retried. |
| Running Windows application | Owned silent FLAC fixtures displayed embedded metadata and artwork. Timed LRC advanced with playback; pause, manual browsing, automatic return and offset-adjusted line seek were operated. Untimed embedded text remained ordinary lyrics. |
| Artwork color | The running dark-theme view switched between two cover colors. Library/settings playback bars retained the application scheme; the now-playing bar used the cover scheme. Filled play/replay controls used their component foreground roles. |
| Navigation and motion | Existing normal/scaled/reduced-motion navigation, volume, interrupted return and queue-transition checks passed. A mid-transition assertion verifies that the page itself is not scaled. The real window opened and returned through the shared-cover route; normal animation speed was restored after slow inspection. |
| Offset restoration | The real native preference retained the fixture's +0.1-second offset across a Dart application restart. The dialog's adjustment and closure on track replacement passed the existing lyric interaction check. |
| Narrow presentation | The fixed-cover layout passed the existing 720-by-560, 200% text-scale/reduced-motion navigation check. At 720 logical pixels the artwork and lyrics remained in two columns. Larger text/reduced-motion navigation and queue/volume recovery are covered by the existing workspace tests. |

## Adaptive wave follow-up

The [wave decision](../architecture/0006-playback-tempo.md) owns tempo
estimation, live motion, fallback behavior and resource limits. The detector
comparison covered native packaging, known-tempo and real music, silent and
invalid input, cache invalidation, cancellation and cleanup. Centered sampling
reported a synthetic change from 90 to 140 BPM near 22 seconds, compared with
28 seconds for the previous window. Complex music can still give an ambiguous
metrical level.

Real-track checks confirmed that the live signal was independent of playback
mute and the offline decoder. The Windows Profile player retained wave phase
through pause and resume, reanalyzed after seeks and handled artwork, color
and track changes. Desktop checks included narrow and wide layouts.

## Qualification boundary

No source music collection was scanned or changed, and no second audio owner was introduced.

The original R4 checks ran locally. The [R9 record](r9-reliability-and-release.md)
covers later endurance, hardware and distribution checks.
