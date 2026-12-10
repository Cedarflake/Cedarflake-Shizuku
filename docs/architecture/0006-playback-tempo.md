# Playback tempo analysis

Status: accepted

## Context and decision

The seek wave uses an estimated track tempo. Analysis is an optional listening capability;
the playback session remains the sole owner of audible output and transport.

Reuse the admitted mpv_audio_kit 0.8.1 public raw-property API for a separate silent
decode. Its visualization PCM stream contains overlapping snapshots and cannot supply
continuous analysis input. The native PCM output is untimed, fixed to mono float32 at
22050 Hz, limited to 60 seconds and configured without audio-device fallback.
It writes at most approximately 5.3 MB into a unique temporary directory. The decoder
retires before the samples are read, and the directory is removed when the job finishes.

SoundTouch 2.4.1 supplies an approximate tempo through its public getBpm API.
This estimate controls decorative motion, not a displayed musical measurement or
beat grid. Harmonic ambiguity is accepted: a detector may choose a slower or faster
metrical level. Keep upstream DSP and peak selection unchanged; do not guess
corrective multipliers or infer tempo from unfiltered getBeats intervals.

Presentation maps two estimated beats to one wave cycle, bounded to 600–1800 ms.
An unavailable estimate retains the 750 ms fallback. These limits keep detection
errors from producing a nearly stationary or excessively fast animation. Only track
replacement changes the estimate; seeking and window resizing do not restart analysis.

The local soundtouch_bpm package uses the standard Dart native-assets build hook.
Its pinned upstream sources, LGPL notices and thin exception-safe C ABI are kept
with the package. Windows bundles the corresponding source under data/licenses and
keeps the DLL replaceable. The Flutter license registry exposes the same notices.

## Ownership and bounds

PlaybackTempo observes track replacement, requests cancellation of obsolete work and
waits for its completion before starting the latest selection. Stale results cannot
update the displayed tempo. Shutdown detaches observations and joins active work.

MpvTempoAnalyzer owns file inspection, the offline decoder, temporary PCM and a
32-entry memory cache keyed by normalized path, file size and modification time.
Inspection rejects reparse points and cloud placeholders before reading media.
Only the selected track is analyzed; the library is not rescanned and source tags
are never written. The source fingerprint is checked again before caching a result.

Detection runs on a worker isolate with 4096-frame blocks. Cancellation crosses a
SendPort and is checked between blocks; the worker releases the detector and file
before completing. A 15-second deadline requests cancellation of decoding or detection.
Blocking native finalization and individual filesystem calls must still return before
retirement completes. The native boundary independently bounds input to 90 seconds
and retires handles explicitly, with a NativeFinalizer as a fallback.

Unavailable media, silence and unusable estimates leave the wave on its fallback
period. Native/backend errors stay in the adapter and do not change playback state.
The existing Slider retains seeking, focus and semantics; changing tempo only updates
the track animation period. Pause, hidden views and reduced motion freeze the phase.
The track shape reads that phase during paint. A RenderProxyBox subscribes only while
attached and marks painting dirty; wave ticks do not rebuild SliderTheme or request
layout/semantics work. Slider continues to own all pointer and keyboard input.

## Alternatives and validation

Using the current playback PCM snapshots would duplicate samples. Adding another
decoder would duplicate the admitted libmpv capability. Reimplementing tempo detection
would add DSP maintenance without a demonstrated need.

Qualify known-tempo and silent PCM through the packaged decoder and detector, source
preservation, cache invalidation, cancellation and stale-result rejection. Verify wave
phase continuity and the actual playback/pause/track-change flow before admission.
Known-tempo checks establish representative detection and cache invalidation, not
an accuracy guarantee across genres. Complex accents, weak beats and variable-tempo
tracks can select a different metrical level. Queen Mary also selects half-time
on some fixtures; its GPL integration is not admitted for this visual-only use.

## Evidence

- [Pinned source and build APIs](../../third_party/soundtouch_bpm/UPSTREAM.md)
- [mpv PCM output](https://mpv.io/manual/stable/#audio-output-drivers)
- [Native PCM driver](https://github.com/mpv-player/mpv/blob/v0.42.0/audio/out/ao_pcm.c)
- [SoundTouch BPM API](https://codeberg.org/soundtouch/soundtouch/src/tag/2.4.1/include/BPMDetect.h)
