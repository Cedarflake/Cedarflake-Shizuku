# Playback tempo analysis

Status: accepted

## Context and decision

The seek wave combines estimated tempo with current audio strength and activity.
Analysis is an optional listening capability; the playback session remains the sole
owner of audible output and transport.

Reuse the admitted mpv_audio_kit 0.8.1 public raw-property API for a separate silent
decode. Its visualization PCM stream contains overlapping snapshots and cannot supply
continuous analysis input. The native PCM output is untimed, fixed to mono float32 at
22050 Hz, and configured without audio-device fallback. Analyze a centered 12-second
window at two-second playback-position intervals, clamped to the file's boundaries.
Each request supplies mpv's documented start and length options.
It writes approximately 1.1 MB into a unique temporary directory. The decoder
retires before the samples are read, and the directory is removed when the job finishes.

BASS 2.4.18.3 and BASS FX 2.4.12.6 supply an approximate tempo through the public
`BASS_FX_BPM_DecodeGet` API. Configure 40–320 BPM with no automatic-doubling flag.
Pass only the bounded decoded PCM in an in-memory float WAV to a decode-only stream;
initialize the BASS no-sound device, never a playback device.
This estimate controls decorative motion, not a displayed musical measurement or
beat grid. Harmonic ambiguity is accepted: a detector may choose a slower or faster
metrical level. Keep upstream DSP and peak selection unchanged; do not guess
corrective multipliers or infer tempo from unfiltered beat intervals.

Without live measurements, presentation maps two estimated beats to one wave cycle,
bounded to 500–1800 ms. An unavailable estimate retains the 750 ms fallback. These
limits keep detection errors from producing a nearly stationary or excessively fast
animation. Publish the
median of the latest three usable segment estimates to suppress isolated outliers;
the first estimate is available immediately, and two consecutive unavailable segments
restore the fallback. Do not count a cached segment again after pause/resume.
Seeking resets that short history and analyzes the new position. The window and median
introduce recognition latency; this is not beat-phase synchronization. Resizing has no
effect on analysis or wave speed.

## Current-audio motion

Reuse mpv_audio_kit's public pre-filter tap and BandProcessor. The audible backend adds
an unconstrained AformatEffect as a dedicated, pass-through tap stage before output
volume. Offline tempo players must not add this stage. The plugin's output PCM and
waveform are process-global and cannot isolate these simultaneous players; the named
filter tap avoids that interference. Initialize the player before obtaining its tap.

MpvPlaybackDynamics owns a persistent isolate, its tap subscription and message ports.
It retains one active frame and one latest pending frame. BandProcessor performs
overlap handling, FFT and band smoothing on that worker, with 1024 samples, 32 bands
and twofold overlap. The worker also measures RMS level and average positive band
change per second. Activity expresses spectral change, not a beat count or BPM.
Seek resets the generation and history; time discontinuities do the same. Superseded
results are rejected, and closing joins the worker before the player is disposed.

PlaybackController exposes a separate read-only signal notifier, gated by source
generation, playback intent, buffering, seek state and proximity to the playback clock.
Signal frames do not notify transport or rebuild the playback bar. Analysis failure
ends that optional stream and falls back without changing playback state.

The wave maps level and spectral activity to a bounded visual strength with exponential
smoothing: an 80 ms attack time constant follows accents, and a 180 ms release avoids
abrupt deceleration between them. Strength supplies up to 950 ms of period change and
BPM at most 150 ms; the resulting cycle is 500–1600 ms. This limits the visible impact of metrical aliases
without presenting corrected BPM values. The existing Slider input, track geometry
and paint-only invalidation remain in place. A single Ticker integrates elapsed frame
time using the current period; frequent signal updates do not restart its clock.
Frequency updates preserve phase. Pause, hidden views and reduced motion still freeze it.

## Native packaging

The local bass_bpm package uses the standard Dart native-assets build hook. Download
official archives, verify pinned SHA256 digests and extract only the two Windows x64
DLLs. Reuse verified build-cache artifacts; do not track proprietary binaries or depend
on machine-specific paths. The wrapper validates input and releases the BPM state,
stream, no-sound device and native allocation in finally blocks.

BASS is closed source and free for qualifying non-commercial use; commercial use
requires an appropriate license. This distribution condition is accepted for the
detector without changing the application's own license. Windows bundles the required
notices under data/licenses; Flutter's license registry exposes both BASS and BASS FX.

## Ownership and bounds

PlaybackTempo observes track, position and transport state. Normal forward progress
coalesces into one latest pending segment without repeatedly cancelling a slower job.
Track replacement, reopening and seeking invalidate obsolete results. Pause,
buffering, completion and retirement stop new analysis and cancel the current request.
Resume schedules the current segment. Cancelled work retires before the next request;
stale results cannot update the displayed tempo.
Shutdown detaches observations and joins active work.

MpvTempoAnalyzer owns file inspection, the offline decoder, temporary PCM and a
32-entry memory cache keyed by normalized path, file size, modification time and
segment start/length.
Inspection rejects reparse points and cloud placeholders before reading media.
Only the selected track is analyzed; the library is not rescanned and source tags
are never written. The source fingerprint is checked again before caching a result.

Detection runs on a worker isolate. Cancellation crosses a SendPort and is checked
before and after file reading and the bounded native call. Native detection is
synchronous: cancellation joins its return instead of freeing an in-use native stream.
The worker releases every native resource and the file before completing. A 15-second
deadline requests cancellation of decoding or detection; individual filesystem and
native calls must return before retirement completes. The native wrapper independently
bounds input to 60 seconds and rejects non-finite samples.

Unavailable media, silence and unusable estimates leave the wave on its fallback
period. Native/backend errors stay in the adapter and do not change playback state.
The existing Slider retains seeking, focus and semantics; changing tempo only updates
the track animation period. Pause, hidden views and reduced motion freeze the phase.
The track shape reads that phase during paint. A RenderProxyBox subscribes only while
attached and marks painting dirty; wave ticks do not rebuild SliderTheme or request
layout/semantics work. Slider continues to own all pointer and keyboard input.

## Alternatives and validation

Using the current playback PCM snapshots would duplicate samples. Source-file decoding
remains with libmpv; BASS consumes only its bounded float PCM. BASS's CallbackSet can
process a decode-only push stream, but requires a reliable continuous PCM transport
that the admitted visualization interface does not provide. Native callback comparisons
on real music retained the same metrical ambiguity; longer independent windows did not
consistently improve it. Local-window decoding reuses the existing adapter and preserves
seek isolation without a second PCM bridge. Reimplementing tempo detection would add
DSP maintenance without a demonstrated need.

SoundTouch's fixed valid range ends at 190 BPM and produced third-time aliases on
some fast tracks. BASS FX's configurable range improved those real-track examples
without editing the detector or adding per-song correction. Whole-track BASS analysis
also produced inconsistent metrical choices, so analysis retains the same bounded window.
Mixxx 2.5.6 was compared through its complete Queen Mary analysis workflow, including
predominant-tempo selection; that GPL implementation is not integrated. The selected
backend remains an approximate input for decorative motion.

Qualify known-tempo and silent PCM through the packaged decoder and detector, source
preservation, segment-aware cache invalidation, cancellation and stale-result rejection.
Include two different tempos in one file, advancing playback position, forward/backward
seek, pause/resume and isolated outliers. Verify wave phase continuity and the actual
playback/pause/track-change flow before admission.
Known-tempo checks establish representative detection and cache invalidation, not
an accuracy guarantee across genres. Complex accents, weak beats and variable-tempo
tracks can select a different metrical level. Both known-tempo signals and real music
are required when comparing detectors; synthetic pulses alone do not establish
usefulness on the music library.

## Evidence

- [Pinned artifacts, notices and build APIs](../../third_party/bass_bpm/UPSTREAM.md)
- [mpv PCM output](https://mpv.io/manual/stable/#audio-output-drivers)
- [Native PCM driver](https://github.com/mpv-player/mpv/blob/v0.42.0/audio/out/ao_pcm.c)
- [BASS distribution and licensing](https://www.un4seen.com/bass.html)
- [BASS FX BPM API](https://documentation.help/BASS_FX/BASS_FX_BPM_DecodeGet.htm)
- [BASS continuous decode-stream example](https://www.un4seen.com/forum/?topic=13319.0)
- [Mixxx beat analysis](https://github.com/mixxxdj/mixxx/blob/2.5.6/src/analyzer/analyzerbeats.cpp)
- [mpv_audio_kit visualization APIs and examples](https://pub.dev/documentation/mpv_audio_kit/latest/topics/Visualizer%20and%20analysis-topic.html)
- [FFmpeg aformat](https://ffmpeg.org/ffmpeg-filters.html#aformat)
