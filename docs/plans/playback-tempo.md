# Tempo-driven playback motion

Status: completed follow-up to R4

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
- Run at most one analysis off the UI isolate. Supersession cancels obsolete work;
  retirement joins it and releases native handles and temporary PCM.
- Keep analysis and a bounded result cache behind a playback application port.
  Do not rescan the library or persist estimates into source tags.
- Retain the Material Slider and existing wave track. Update frequency without
  resetting phase; pause, hidden views and reduced motion retain their current behavior.

## Sequence and checks

1. Verify offline decoding, known-tempo fixtures, cancellation, native packaging and notices.
2. Connect a latest-track analysis owner to production composition, including retirement.
3. Map usable estimates to a restrained wave period; retain width/duration independence.
4. Check stale results, cache bounds, unreadable/silent input and cleanup, then exercise
   the integrated wave through playback, pause and track replacement.

The real-track comparison with BASS FX and Mixxx led to replacing SoundTouch's fixed
45–190 BPM detector. Analysis retains the opening 60-second window: whole-track
aggregation did not consistently improve estimates. The native-asset package,
same-input real-track results, silent/invalid input, cleanup and actual track-change
motion have passed their applicable checks.
Metrical ambiguity remains possible; do not correct individual songs with hard-coded multipliers.

Native detection, application lifetime and presentation operate together. The estimate
describes the sampled opening; beat-phase synchronization and variable-tempo tracking
are outside this change.
