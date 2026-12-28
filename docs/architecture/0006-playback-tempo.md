# Playback tempo analysis

Status: accepted

## Context and decision

The seek wave continuously blends impulsive, elastic and sustained movement from
current audio evidence. Estimated tempo remains a fallback when live evidence is unavailable.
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
overlap handling and FFT on that worker. Select 1024, 2048 or 4096 samples according
to sample rate, retaining approximately the experiment's spectral resolution, with
fourfold overlap. Its public bins contain normalized dB values, so the feature
adapter restores magnitude before harmonic/percussive separation.
Activity expresses spectral change, not a beat count or BPM.
The local dependency adds an optional per-hop callback to its existing processor:
the snapshot-only API otherwise discards short onsets between tap updates. The
callback follows the same sample deduplication and FFT, supplies sample-relative
timestamps and leaves the default snapshot behavior unchanged. Its scope and
compatibility check are owned by `third_party/mpv_audio_kit/SHIZUKU_PATCH.md`.
Seek resets the generation and history; time discontinuities do the same. Superseded
results are rejected, and closing joins the worker before the player is disposed.

PlaybackController exposes a separate read-only signal notifier, gated by source
generation, playback intent, buffering, seek state and proximity to the playback clock.
Signal frames do not notify transport or rebuild the playback bar. Analysis failure
ends that optional stream and falls back without changing playback state.

The admitted processor provides spectra, not onset or harmonic/percussive evidence.
The adapter extends these spectra using the methods exercised in the native experiment:
positive mel-power spectral flux in low/mid/high bands, time/frequency median separation,
and bounded autocorrelation of the onset envelope. These follow the documented
[onset strength](https://librosa.org/doc/1.0.1/api/generated/librosa.onset.onset_strength_multi.html),
[median HPSS](https://librosa.org/doc/1.0.1/api/generated/librosa.decompose.hpss.html) and
[tempogram](https://librosa.org/doc/1.0.1/api/generated/librosa.feature.tempogram.html)
methods. The experiment used librosa offline; production reuses the admitted Dart
FFT and implements only causal feature reduction. It does not bundle Python or
perform genre classification. Live tap updates are approximately 33 ms apart;
each update can carry several approximately 10–12 ms FFT hops. Causal history and
adaptive normalization differ from whole-song, centered analysis.
Onsets retain their original strength while a bounded 40 ms lookahead confirms the
peak. The slower H/P measurement uses the middle of a 300 ms history window, adding
approximately 150 ms of timbre latency without delaying the onset path. A fixed-size
cumulative percentile histogram normalizes each band's flux; short rolling windows
would promote a quiet passage's small attacks into strong accents. Seeking and source
replacement reset this evidence; a fresh position initially has less normalization history.
The native tap retains at most 4096 samples per channel. At sample rates above
approximately 124 kHz, a 33 ms interval can omit samples; its decorative evidence
remains approximate and does not promise sample-continuous onset accuracy.

Presentation combines weighted onset density, sustained energy and rhythmic regularity
using the accepted experiment's continuous mixture. Percussive evidence gates impulse
weight so numerous harmonic note attacks do not automatically become forceful kicks.
The mixture changes wavelength, amplitude and shape; a new accent briefly pushes,
holds and rebounds the same wave. A shared distance clock translates existing waves
in logical pixels rather than cycles; dense mixtures move faster than sustained ones
without multiplying speed by their wavelength. The whole visible track shares one
wavelength. Its phase anchor follows the visible midpoint with explicit phase
compensation, so resizing or seeking does not shift the pattern. Uniform wavelength
changes stretch about this midpoint; their extra crest displacement at either end
is limited to 20% of the frame's actual forward travel, including during accent
holds. This keeps density changes from overwhelming translation or reversing crests.
Mixtures ease over 450 ms and base style over 650 ms. Wavelength uses an 850 ms
target response subject to that displacement limit; wider visible tracks morph more
gradually while their translation speed stays independent of window size.
Accents add a positive, critically damped displacement to the shared distance clock;
the displacement returns to zero, so repeated accents do not accumulate braking.
The return cannot consume more than 65% of a frame's baseline travel. Pause retains
the displacement; seek/source replacement rebases the clock at its displayed distance.
Amplitude remains bounded to 2–6 logical pixels. No song names, metadata genres or
hand-authored timestamps influence the mixture.

The existing Material Slider input and paint-only invalidation remain in place.
Frequent signal updates do not restart its clock, rebuild SliderTheme or request
layout. The public track-shape extension paints bounded cubic segments proportional
to visible width. Pause, hidden views and reduced motion freeze the displayed wave.
Seek and source replacement clear transient evidence while retaining its displayed
phase and shape. Missing or stale live evidence smoothly returns to the tempo fallback.

## Repeated kick motion

The existing tempo worker also reads the same 22,050 Hz mono buffer for scheduled
attacks. The analysis uses up to 12 seconds of samples. The detector separates
35–155, 155–800 and 800–4800 Hz bands. It uses the already packaged fftea 1.5.0+1
(Apache-2.0) directly for autocorrelation in overlapping 3.2-second windows.
Local period and phase narrow the search to actual attack edges. Evidence includes
the bass tail, persistence of midrange harmonics, high-frequency repetition and
at least two neighbouring attacks. The detector never fills gaps with synthetic beats.

PlaybackTempo maps window-relative times onto the source clock. The cached result
shares the decoder's fingerprint and cancellation lifetime. Refreshing a window
cannot retrigger a stroke in progress. The presentation clock interpolates source
positions for up to 500 ms and schedules a small compression before the attack,
followed by an accelerated stroke and a short catch. Its displacement returns to
zero within the beat. The same attack attenuates the live impulse in proportion
to its weight. Wavelength limits use the resulting net travel, including the catch.
The existing live mixture continues between hits and whenever analysis is unavailable.

## Phrasing and dynamics

The tempo worker reuses the same mono window and the admitted fftea transform.
A centered 1024-sample Hann window advances every 10 ms. Positive mel flux with
a two-hop lag supplies midrange arrivals. Comparing neighboring pitch bands
before and after each arrival separates changing notes from sustained energy.
Local continuity, recurring attacks and accompaniment gate the effect so gaps
between spoken syllables do not drive the melodic response.

The worker publishes a 50 Hz envelope with the existing segment result. No PCM
or spectra enter the presentation cache. The interpolation clock and output
delay are shared with scheduled strokes. Centered statistics use the available
window, so the first and last phrases and a fresh seek have less context than
whole-recording analysis. Missing windows ease back to the live mixture.

Closely spaced notes increase travel and shorten spacing. Individual pitched
attacks lift and decay with their measured spacing. A persistent low end with
room between attacks adds height. An abrupt, sustained drop after a moving
phrase eases travel and height until the sound returns. Scheduled strikes retain
their measured time and compression. Dense runs recover part of the slow return
after each strike, independently of the stroke's own displacement. The rate of
stretch at either visible end is also capped at 28.2 logical pixels per second.

## Output-specific wave timing

While mpv uses automatic WASAPI routing, the Windows runner watches the multimedia render
endpoint through Core Audio notifications. A worker resolves its identifier and display name.
The platform thread delivers changes to a single composition-owned subscription. A future
explicit output selection must report the selected endpoint instead. Preferences key the
delay by a digest of the endpoint identifier. A missing endpoint disables calibration.

The seek track subtracts the saved delay from the clock used for scheduled strokes and phrasing.
Short bounded queues defer live features, accents and tempo changes. A discontinuity
clears old evidence. Neither audio nor the progress and lyric clocks are rescheduled.

A calibration session owns a separate mpv stream playing a synthesized, temporary mono
loop through the same automatic output. Both tap sampling and the preview follow reported
playback positions. Count each beat once. At least five of eight taps must fall within
90 ms of the median. Round their mean to 5 ms for the initial suggestion. This estimates
the listener's preferred alignment, including tapping bias. Resume the suspended song
only if calibration still owns its pause when the preview audio closes. A new playback
command or shutdown can revoke that permission during cleanup. Shutdown joins
calibration before retiring the listening session.

## Native packaging

The local bass_bpm package uses the standard Dart native-assets build hook. Download
official archives, verify pinned SHA256 digests and extract the matching BASS
and BASS FX libraries. Use PE for Windows, ELF for Linux and matching slices
of the universal libraries for macOS. Verify each macOS slice after extraction.
Reuse verified build-cache artifacts. Do not track proprietary binaries or depend
on machine-specific paths. The wrapper validates input and releases the BPM state,
stream, no-sound device and native allocation in finally blocks.

BASS is closed source and free for qualifying non-commercial use; commercial use
requires an appropriate license. This distribution condition is accepted for the
detector without changing the application's own license. Windows bundles the required
notices under data/licenses. Linux and macOS include them in the Flutter
asset bundle. Flutter's license registry exposes both BASS and BASS FX.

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
