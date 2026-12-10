# Tempo-driven playback motion

Status: active follow-up to completed R4

## Outcome

Estimate the current local track's BPM with a maintained detector and use it to vary
the existing seek-wave cycle. Keep the 750 ms fallback when no useful estimate is
available. Playback, seek, volume and source media remain unchanged.
Approximation and metrical ambiguity are acceptable for this visual use. Bound the
animation period instead of requiring beat-grid accuracy or tuning the detector
against individual tracks. Retain SoundTouch's LGPL boundary.

## Reuse and integration

- Qualify SoundTouch's existing BPM detector and its distributable license/source.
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

The admitted detector currently accepts 45–190 BPM and analyzes the opening 60 seconds.
High-tempo and variable-tempo tracks can produce slower metrical aliases; high-tempo
qualification remains open. Evaluate a supported wider-range approach against slow and fast
references before changing the mapping. Do not correct individual songs with hard-coded multipliers.

The follow-up completes when native detection, application lifetime and presentation
operate together. It estimates overall tempo; beat-phase synchronization and variable-tempo
tracking are outside this change.
