# R3 playback session acceptance

- Date: 2026-12-04
- Result: integrated stage exit passed on the Windows x64 development host
- Toolchain: the pinned Flutter 3.51.0-1.0.pre-357 SDK and locked dependencies

## Verified scope

The [session architecture](../architecture/0004-basic-playback.md#application-owned-playback-session)
and [interaction contract](../product/interaction.md#playback-queue-and-feedback) own
queue policy and presentation. The completed implementation plan has been retired; lasting
ownership and the window-edge correction are recorded in the application and Windows ADRs.

| Check | Observed result |
| --- | --- |
| Session and library integration | 38 affected tests passed across session, external activation, browser, library controller and SQLite adapter. The existing 201-track fixture verifies full-list admission independently of browser pagination. |
| Final player and caption interactions | 11 tests passed across playback workspace and window frame: scaled/reduced-motion navigation, volume popover, keyboard seek and return focus, queue remove/clear, drag reorder, replacement during a drag, repeated failed retries and output errors following skips. |
| Native Windows workflow | The production SQLite/mpv integration passed with seven licensed/synthetic formats at zero volume. Next/previous, missing-file skip, row retry after restoring a fixture, clearing without stopping current audio, single-track replacement and retirement during loading completed. Source fixture bytes remained unchanged. |
| Presentation | The actual running page displayed the queue count with its unit and the header actions at the right edge. The final Debug build loaded the standard 72 x 56 medium/wide playback-button allocation. |
| Build and static checks | Final Debug build, Flutter analysis and whitespace checks passed. Temporary acceptance instances exited; the original development window was preserved. |

## Issues repaired during review

- A non-media error immediately after a skipped file now replaces the older skip notice.
- Starting another attempt invalidates notification deduplication. SnackBars retain the library's
  unique fallback keys, so a repeated error receives an enabled Retry action.
- A drop from an older queue cannot apply indices to a replacement collection of the same length.
- Caption padding and readonly titles participate in window movement without covering buttons.
  Windows native frame hit testing owns resizing; the duplicate client-area resize overlay is removed.
- The queue header reserves the remaining row width before its action buttons. Playback-button
  allocation no longer compresses the admitted medium/wide component below its minimum width.

## Queue motion and transport follow-up

- The 11 playback-workspace checks pass, including interruption/reversal, single queue attachment
  across browsing and Now playing, retained scroll position, narrow layout, reduced motion and
  keyboard return. Existing playback, retry and queue-edit behavior remains covered.
- Static analysis passed. The current development window loaded the changes through Flutter attach;
  no additional application window was launched. Native pointer checks confirmed the updated
  control hierarchy and icon alignment, queue open and Escape close. No new native-audio run was
  needed for this presentation-only change.
- Transport uses primary fill for play/pause, tonal previous/next buttons and standard shuffle/repeat
  controls. The 28dp main icon has matching 22dp horizontal and 14dp vertical padding inside 72 x 56.
- Supporting-panel springs come from the installed library. Button state feedback remains native
  to the component and is not claimed to use spring physics.

## Queue activity follow-up

On 2026-12-10, all 14 playback-workspace tests passed. The new regression keeps queue entries
unchanged while checking pause, resume, buffering and completion across browsing and Now playing.
Only the current row's activity indicator subscribes to transport updates.

The current Windows Debug build played synthetic silent audio through the production backend.
Commands ran on the application event loop through Flutter's debug service. Inspector captures
showed changing indicator frames while playing, identical frames after pause and changing frames
after resume. The requested 8 dp space below the queue divider loaded through hot reload and was
visually checked in the running page. Native pointer activation was unavailable for this run.
Flutter analysis, the Windows build and normal application shutdown passed.

## Desktop pointer exit review

The current development executable was rebuilt and opened from its normal path with the current
Dart assets. The native runner change cannot be loaded through Flutter hot reload.

| Check | Observed result |
| --- | --- |
| Edge geometry at 125% Windows scaling | The visible outline is 1 physical pixel. Top and left resize targets span offsets -8 through 0 from their visible edge; right and bottom span 0 through 8. All four retain the full 9-pixel native target. Side and bottom visible bounds match the original frame. |
| Pointer resizing | Dragging the visible top edge down by 25 physical pixels reduced height by 25 while preserving width. The outline remained thin. |
| Maximize and restore | Double-clicking the adjacent caption area maximized the window. The existing Restore button returned to the regular window with the thin outline and retained resize frame. |
| Build and review | The native runner build passed and its binary was loaded from the normal development path. Focused review covered subclass retirement, SDK declarations and the unsupported-attribute fallback. Existing Dart/session checks were reused because their source did not change. |

The DWM border-placement path was exercised on the current Windows 11 host. Systems without
that attribute retain the plugin's original inward top resize target; this fallback and other DPI
configurations require real-device qualification. Caption movement continues through the unchanged
`DragToMoveArea`; this follow-up verified its double-click action but did not establish additional
continuous-pointer movement evidence.

The remaining R3 desktop gate passed. R3 is complete; subsequent delivery status belongs to the
[roadmap](../roadmap.md). Broader DPI/hardware qualification remains with its reliability stage.

Queue restoration, gapless transitions, audio effects, device switching and broad performance
qualification retain their roadmap stages. No remote is configured, so hosted CI has not run.
