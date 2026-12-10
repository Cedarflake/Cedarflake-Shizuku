# R4 regular listening acceptance

- Date: 2026-12-04
- Result: implementation complete; final desktop qualification remains open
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

## Current qualification boundary

The compact offset dialog, fixed artwork area and desktop lyric input await final running-window
review. Light-theme presentation and the final integrated visual review remain before the R4 stage exit can close. No source music collection was
scanned or changed, and no second audio owner was introduced.

This stage does not qualify long-session memory, broad device/DPI coverage, advanced audio or
release packaging. Those remain with their roadmap owners. No Git remote is configured, so
hosted CI has not run.
