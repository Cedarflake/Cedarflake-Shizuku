# R7 — Windows and player forms

Extend the restored R6 session on Windows. Keep one process, window, queue, playback
clock, artwork source and set of commands. All forms must preserve the library route,
current track, selection and playback state. No file association, desktop lyrics,
waveform presets, alternate audio engine or R8 audio processing is included.

## Sequence

1. Extend the existing window_manager adapter and the nativeapi tray/menu APIs.
   Add a resident tray icon, show/activate, transport, status and explicit exit.
   Share one close decision between the caption and native close requests. Default
   to asking, allow remembering a tray or exit choice, and preserve a visible
   recovery path when tray setup fails. Retire resources only on actual exit.
2. Inspect the admitted mpv_audio_kit SMTC implementation before connecting it.
   Publish the selected track, including a paused restore, with metadata, artwork,
   position and transport capabilities. Use one command owner, no duplicate media
   key hook. Reuse nativeapi shortcuts where supported. Provide a settings subpage
   for unassigned global shortcuts, conflicts, reassignment and clearing.
3. Reuse Material UI 1.14.0, the existing preference adapter pattern and listening
   layout for interface fonts, cover color, lyric font, size, weight, spacing and
   alignment. Share a live preview, reset and access from both listening forms.
   Delay indeterminate loading feedback in empty content regions. Retain existing
   content during refresh and progress bars for operations with progress.
4. Add a compact window using the same transport, cover colors and full-width wave.
   Center metadata and hover/focus controls on the same axis. Keep seek independent,
   support pinning and dragging, and keep mini bounds separate from normal placement.
5. Extend Now playing with a fullscreen presentation, idle controls, persistent
   progress, centered artwork without lyrics and an edge-aligned adaptive queue.
   Preserve manual lyric scrolling, focused multi-line lyrics and single-line
   metadata with full text available on demand.

## Checks and exit

Use the pinned SDK and serial verification workflow. Exercise close/cancel/remember,
tray restore, activation, paused recovery, failed registrations and retirement.
Check shortcuts against conflicting assignments and system media commands against
the current session. Check switching forms with the queue open, wide and narrow
windows, large text, keyboard focus, reduced motion and long metadata. Inspect real
Windows integration with isolated data and silent fixtures. Resolve blocking
regressions before advancing the roadmap. Leave R8 pending.
