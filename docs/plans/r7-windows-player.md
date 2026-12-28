# R7 — Windows controls and player forms

Use the [Windows controls](../product/interaction.md#windows-controls) and
[player forms](../product/interaction.md#listening-forms-and-appearance) as
the expected behavior. The [roadmap](../roadmap.md#delivery-sequence) owns
stage status. Reuse the [desktop checks](../acceptance/playback-stability.md#native-windows-checks)
for tray, taskbar, session commands and window transitions.

## Physical controls

1. Restore a paused queue on Windows. Select Shizuku in the system media panel.
   Use the keyboard's media keys, then the headset's supported buttons. Check
   play, pause, previous and next against the current song and queue.
2. Repeat with the playlist reordered and a repeated song in the queue. Switch
   between normal, mini, fullscreen and tray. Each press must act once on the
   intended queue entry. Check metadata, artwork, timeline and enabled actions
   in Windows. A paused restore must stay silent until Play.
3. Exercise an assigned shortcut while another application has focus. Check
   conflicts, reassignment and clearing. Exit the player and verify that it
   releases its shortcuts, tray icon and media session.

## Checks and exit

Use the [Windows qualification](r9-reliability-and-release.md#windows-hardware-and-display)
to check display changes and input on the same equipment. Verify that switching
forms preserves the library route, selection, queue, lyric position and playback.
Check the mini window's placement separately from normal bounds. Verify cancel,
hide, restore and explicit exit, including the visible recovery path when the tray
is unavailable. Repeat affected paths for large text, long metadata, keyboard
focus and reduced motion when presentation changes.

Record physical input separately from injected commands. Include the input
device, player form, expected action and observed result in the
[qualification record](../acceptance/r9-reliability-and-release.md).
