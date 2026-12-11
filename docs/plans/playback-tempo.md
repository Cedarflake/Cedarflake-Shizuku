# Tempo-driven playback motion

Status: implemented; desktop interaction review deferred

## Outcome

Estimate the current local track's BPM with a maintained detector and use it to vary
the existing seek-wave cycle. Keep the 750 ms fallback when no useful estimate is
available. Playback, seek, volume and source media remain unchanged.
Approximation and metrical ambiguity are acceptable for this visual use. Bound the
animation period instead of requiring beat-grid accuracy or tuning the detector
against individual tracks. BASS's non-commercial use conditions and commercial licensing
are accepted for this detector; the project's own license remains unchanged.

## Reuse and integration

- Use BASS 2.4.18.3 and BASS FX 2.4.12.6 through the documented offline BPM API,
  configured for 40–320 BPM without automatic doubling. Pin and verify the official
  artifacts, package their notices and keep the native wrapper replaceable.
- Reuse the admitted libmpv decoder. Its overlapping visualization snapshots are
  unsuitable as continuous detector input; verify a bounded, silent PCM decode.
- Analyze a trailing 12-second window every two seconds of playback, using the
  opening window during initial warm-up. Reuse mpv's start/length options and the
  existing BASS detector rather than adding a second continuous PCM transport.
- Run at most one analysis off the UI isolate. Supersession cancels obsolete work;
  retirement joins it and releases native handles and temporary PCM.
- Keep analysis and a bounded result cache behind a playback application port.
  Do not rescan the library or persist estimates into source tags.
- Retain the Material Slider and existing wave track. Update frequency without
  resetting phase; pause, hidden views and reduced motion retain their current behavior.

## Sequence and checks

1. Add bounded source offsets to the existing decoder and include the segment in cache keys.
2. Observe playback position, seek and transport state; serially analyze the latest segment,
   cancel obsolete work and suspend analysis during pause, buffering or retirement.
3. Retain the existing wave mapping and phase continuity while publishing a three-result
   median of changing estimates, without octave correction or song-specific rules.
4. Verify tempo changes within one audio file, seek supersession, pause/resume, errors,
   cache invalidation and cleanup. Inspect real tracks at multiple positions and the running wave.

The real-track comparison with BASS FX and Mixxx led to replacing SoundTouch's fixed
45–190 BPM detector. Whole-track aggregation did not consistently improve estimates.
The native-asset package, same-input real-track results, silent/invalid input, cleanup and actual track-change
motion have passed their applicable checks.
Metrical ambiguity remains possible; do not correct individual songs with hard-coded multipliers.

Completion requires changing wave periods during the same track, correct re-analysis
after seeking, and responsive playback controls while analysis runs. The detection
window adds recognition latency; beat-phase synchronization remains outside this change.

Segment detection, continuous native playback, cancellation, pause/resume, reopening,
slow-job coalescing and wave phase checks pass. A 90-to-140 BPM change at 20 seconds
was published near 28 seconds during native playback. The updated Windows build is
running; its final visual/pointer review is deferred at the user's request.
