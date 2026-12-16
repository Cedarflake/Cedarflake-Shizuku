# R8 — Advanced audio

Keep the existing Windows player, one application queue and one media clock across
the main, fullscreen and mini views. Follow the [playback decisions](../product/interaction.md#playback-preferences).
The [roadmap](../roadmap.md#delivery-sequence) owns stage status.

## Reuse and gaps

Start with the [admitted backend](../architecture/0004-basic-playback.md#audio-engine)
and the [capability registry](../development/dependency-candidates.md). Inspect the
pinned Windows build with isolated silent fixtures before relying on any filter.

- The wrapper exposes rate, pitch correction, ReplayGain, gain, device selection
  and typed effects. Verify the packaged filters, their ordering and the existing
  pre-format dynamics tap together. Keep native types inside playback adapters.
- The single-source lifetime currently closes the player before loading the next
  track. A gapless flag alone cannot bridge that boundary. Evaluate one prepared
  successor on the same native player while PlaybackSession retains queue authority.
  Match native entry changes to queue occurrences. Invalidate prefetch on edits
  and replacement. Playlist completion only signals the end of the native list.
- Crossfade needs simultaneous audio and independent gain envelopes. Qualify a
  supported overlap path separately. Do not substitute a fade to silence or change
  the engine without a verified gap and dependency review.
- Reuse Material UI controls, the current volume panel, preference stores, device
  calibration identities and the Windows media binding. Preserve library, queue,
  history and restoration formats. No source edits, system volume changes or new
  device driver are in scope.

## Implementation order

1. Check the packaged engine for rate and pitch changes, device enumeration,
   ReplayGain and filters, native playlist handoff and overlap support. Use
   disposable data and silent input. Keep source inspection, functional checks
   and acoustic qualification distinct.
2. Connect rate, pitch and relative seeking through PlaybackController and the
   existing serialized command path. Persist the preferences. Include the media
   clock, progress prediction, lyrics, wave, history and Windows timeline. Check
   rapid changes during load, pause, seek, replacement, restoration and exit.
3. Add the shared main and mini transport controls and settings entrypoints.
   Inspect long metadata, non-default speed, compact panels, keyboard dismissal,
   focus return, text scaling and reduced motion in the actual application.
4. Connect output choice and recovery to the active endpoint. Bind calibration
   and optional per-device EQ to that endpoint. Test unplug, replug, fallback,
   a missing saved output at startup and independent system volume.
5. Integrate normalization and a single shared EQ state for the dialog and the
   settings page. Test preset edits, switching and persistence, preamp, clipping
   protection, disabled processing, rejected filters and uninterrupted analysis.
6. Qualify gapless transitions, then optional crossfade. Exercise queue edits,
   repeat, shuffle, preloaded-file failure, explicit skips, rate and device changes,
   interrupted overlaps and shutdown. Check metadata, history, lyrics, artwork,
   mixed wave and Windows controls at handoff. Keep buffers and native ownership
   bounded and join all retired resources.

## Exit

Use the [verification workflow](../development/verification.md#stage-exit-review).
Verify the controls together with cold restoration, real Windows output changes
and measured transitions. Silent clocks alone cannot establish pitch, clipping,
gapless sound or the mix. Keep R8 open while required checks are unresolved.
