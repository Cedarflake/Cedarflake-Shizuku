# R8 — Advanced audio

Use the [playback preferences](../product/interaction.md#playback-preferences)
for the expected behavior. The [roadmap](../roadmap.md#delivery-sequence) owns
stage status. The [playback checks](../acceptance/playback-stability.md) cover
command ordering, interrupted handoffs and recovery with timed null output.

## Output changes

1. On Windows, follow the system default, then choose a specific output.
   Check a saved output missing at startup, disconnection during open and
   during playback, fallback to an available speaker and reconnection.
   Include built-in, USB and Bluetooth devices where available.
2. During recovery, seek or pause before the replacement opens. Verify the
   intended song and position, including duplicate queue entries. Check retry
   after a failed replacement and the notice when no output remains.
3. Check the active device's wave calibration and optional EQ memory. Verify
   that app volume and mute remain global. Leave system volume unchanged.
   Combine with the [physical control checks](r7-windows-player.md#physical-controls).

## Listening checks

Use suitable local references at a comfortable level. Keep measurements and
listening observations separate. Record the device, playback path, settings and
section used so a reported discontinuity can be reproduced.

- Compare normal speed with slower and faster playback, with and without pitch
  correction. Check the media clock against seeks, lyrics, progress, wave and
  Windows position in all player forms.
- Compare unprocessed playback with track, album and automatic normalization.
  Check EQ changes, automatic compensation, manual preamp and clipping protection.
  Verify persistence after reopening and recovery from rejected filters.
- Listen across consecutive album tracks, single-track repeat, an ordinary
  crossfade and a manual skip. Check for gaps, clicks, unexpected silence or
  level changes. Toggle crossfade mid-song and verify continuity through the
  next pause or track boundary.

## Transition work

The original Windows r27 filter probe found `afade` and `alimiter` but no
[`acrossfade`](https://ffmpeg.org/ffmpeg-filters.html#acrossfade), `amix` or
`amerge`. A second mixer would have required separate clock and DSP integration.
[ADR 0004](../architecture/0004-basic-playback.md#overlap-output) describes
the current two-input mix and the [packaged PCM source](../../third_party/mpv_audio_kit/SHIZUKU_PATCH.md#pcm-input-for-transitions).

When transition or engine code changes, compare the joined output with a
continuous reference, including sample-rate changes. Measure both inputs,
gain curves and bounded output. Verify the queue cursor, history, metadata,
lyrics, artwork and wave at handoff. Include short tracks, skips on each side
of the crossover, rate changes, seeks, shuffle, edits, invalid successors,
shutdown and paused restoration. Verify resource retirement after cancellation.

## Exit

Use the [stage review](../development/verification.md#stage-exit-review).
Record real output changes and listening results alongside measured transitions
in the [R9 qualification record](../acceptance/r9-reliability-and-release.md).
