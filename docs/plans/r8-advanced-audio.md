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
- Keep the prepared successor on the same native player for gapless playback.
  PlaybackSession retains queue authority. Keep its actual next occurrence,
  including repeat and shuffle, authoritative during an overlap.
  Match native entry changes to queue occurrences. Invalidate prefetch on edits
  and replacement. Playlist completion only signals the end of the native list.
- Use the [overlap output](../architecture/0004-basic-playback.md#overlap-output)
  only when enabled. Verify it separately from native gapless playback.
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

## Transition work

The r27 Windows library accepts `afade` and `alimiter`, but lacks
[`acrossfade`](https://ffmpeg.org/ffmpeg-filters.html#acrossfade), `amix` and
`amerge`. One fade to silence cannot overlap two sources. The
[BASSmix envelope API](https://www.un4seen.com/doc/bassmix/BASS_Mixer_ChannelSetEnvelope.html)
would require another bundled mixer and integration with the existing mpv clock
and DSP. Keep decoding, resampling and output in the existing backend. Use
[mpv's PCM writer](https://github.com/mpv-player/mpv/blob/v0.42.0/audio/out/ao_pcm.c)
and the [live input example](../../third_party/mpv_audio_kit/lib/src/player/mixins/player_pcm.part.dart)
from the pinned `mpv_audio_kit` 0.8.1. Only the two-input envelope and its frame
mapping need application code.

- Check the pinned Windows decoder and output using bounded, isolated PCM probes.
  Compare a continuous reference against the joined output, including sample-rate
  changes. Establish that two sources are present in the mix, gain curves are
  independent, output stays bounded and cancellation releases both inputs.
- Keep transition rules in playback domain, the queue cursor in PlaybackSession
  and driver, sample and teardown work in playback adapters. Use the existing
  processing, volume, output, wave and recovery paths. Qualify an optional mixer
  with the admitted engine before considering new binaries.
- Persist the opt-in and duration with `PlaybackAudio`. Use the existing
  `material_ui` 1.14.0 settings row, [switch](https://api.flutter.dev/flutter/material/Switch-class.html)
  and [discrete slider](https://api.flutter.dev/flutter/material/Slider-class.html)
  with a localized seconds readout below the switch.
  Exercise both modes, speed changes, short files, skips before and after crossover,
  pause, seek, invalid successors, queue changes, repeated entries, exit and
  paused restoration. Verify the shared playback clock against the rendered mix.

## Exit

Use the [verification workflow](../development/verification.md#stage-exit-review).
Verify the controls together with cold restoration, real Windows output changes
and measured transitions. Silent clocks alone cannot establish pitch, clipping,
gapless sound or the mix. Keep R8 open while required checks are unresolved.
