# R4 regular listening acceptance

- Date: 2026-12-05
- Result: integrated acceptance did not pass; stage exit remains open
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

## Integrated Windows review

Review target: `198398d`, on the existing Windows Debug application. Only owned silent FLAC
fixtures were opened through the single-instance file activation path. The existing successful
automated checks above were reused; this review did not rerun the SDK suites or change source code.

| Check | Observed result |
| --- | --- |
| Current-track information | The empty bar displayed `暂无播放`. Both fixture titles and artists appeared in the bar and listening page; the hover tooltip showed the current title and artist. |
| Fixed cover and lyric alignment | Wheel input over the cover did not move the artwork or metadata. The active lyric center aligned with the cover center in the wide layout. Title and artist no longer reserved an extra blank title line. |
| Lyric browsing and focus | Wheel and mouse dragging moved the lyrics; the view returned to the current line after browsing. Tab displayed the lyric focus border, pointer input cleared it, and Shift alone did not restore it. The previous automated motion checks remain the evidence for intermediate easing and post-release inertia. |
| Offset dialog | The compact dialog showed 0.0 seconds, advanced to +0.1 seconds and reset to 0.0. Wheel input outside the modal did not scroll the underlying lyrics. Escape exposed the navigation defect below. |
| Light and dark presentation | The blue-cover dark view and orange-cover light view had readable text and transport icons. The light listening page and its bar used artwork colors; returning to settings restored the application colors. The original System theme preference was restored. |
| Ordinary navigation and queue | Without the offset dialog, Escape closed the queue first and then returned from the player to browsing. The window remained open and responsive after recovery. The current queue row exposed the metadata mismatch below. |

## Open acceptance findings

### P1: Escape from the offset dialog disables the listening page

Observed in the running application: open Now playing, open the lyric-offset dialog, then press
Escape. The dialog closes, but the visible listening page stops accepting transport, return and
lyric actions. Accessibility exposes only the host window controls; no new framework exception
was emitted. A Dart hot restart recovered the existing window without starting another client.

`PlaybackWorkspace` installs its Escape callback outside the nested Navigator. `_closeNowPlaying`
sets `_nowPlaying` to false before popping the Navigator's top route. With the offset dialog open,
that pop closes the dialog while retaining the player route. The remaining player is then disabled
by its `IgnorePointer`, `ExcludeFocus` and `ExcludeSemantics` wrappers.

Repair must preserve the modal's own Escape dismissal and keep player state unchanged while the
modal is on top. Recheck the composed Workspace/dialog path: first Escape dismisses only the dialog
and leaves transport usable; the next Escape returns to browsing. Existing isolated lyric and
workspace checks did not cover this composition.

### P2: Expanded LRC work is not bounded

Static source review found that the detail reader limits source length and newline count, while
`PlaybackLyrics` parses the admitted text on the UI isolate. The admitted flutter_lyric parser
expands multiple time tags on one line into multiple lyric lines, and its layout measures every
expanded line. A 220 KB single source line containing 6,000 time tags and 160,000 text characters
passes the current reader limits but produces about 960 million characters of text-layout work.

This payload was not executed in the user's application. The reachable resource-budget gap is
established by the reader, parser and layout source. Bound source-line size, timestamp expansion
and resulting text work before UI parsing, retaining the admitted parser. Verify the budget with
a small input that exceeds the expanded limit rather than running a large stress payload.

### P2: The current queue row does not receive the loaded metadata

Observed with the externally opened `Warm Silence.flac`: the player and tooltip displayed
`Warm Silence` / `Shizuku Fixture` with artwork, while the current queue row retained the filename,
`未知艺人` and the generic music icon. The queue reads only its original `PlaybackTrack` snapshot;
it does not consume the already loaded listening details.

The current entry should reuse the same resolved details by queue-entry identity. This requires
no new source scan, metadata read, queue replacement or playback restart. Verify that later track
changes cannot publish the old entry's details into the current row.

## Current qualification boundary

R4 remains active until the three findings above are resolved and their affected paths are
rechecked. This review completed the outstanding wide-window cover, focus, compact-dialog and
light-theme inspection; the findings prevent stage exit. No source music collection was scanned
or changed. The application was left open in the library with the silent fixture paused, the
original System theme selected and the navigation rail expanded.

This stage does not qualify long-session memory, broad device/DPI coverage, advanced audio or
release packaging. Those remain with their roadmap owners. No Git remote is configured, so
hosted CI has not run.
