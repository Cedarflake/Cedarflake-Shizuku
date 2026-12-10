# SoundTouch BPM adapter

A Windows Dart FFI package containing SoundTouch's unmodified BPM detector and a
bounded C ABI. The normal Dart/Flutter build hook compiles and bundles
`soundtouch_bpm.dll`; no separate CMake output or downloaded binary is required.

## Use

```dart
final detector = SoundTouchBpmDetector();
try {
  for (final block in continuousMonoFloatBlocks) {
    detector.addSamples(block);
  }
  final double? bpm = detector.finish();
} finally {
  detector.dispose();
}
```

Run analysis on a worker isolate. Input consists of continuous, non-overlapping
mono float32 PCM at 22050 Hz. Each block contains 1–4096 finite frames; one
detector accepts at most 90 seconds. The application owns decoding, cancellation,
the selected analysis interval and result caching. Check cancellation between
blocks and dispose the detector when superseded.

`finish` is allowed once. It returns the official `BPMDetect.getBpm()` aggregate
estimate when finite and positive, or null when unavailable, including silence.
The upstream detector's accepted range is 45–190 BPM. The wrapper does not use
`getBeats`, add a tempo algorithm, alter DSP constants or multiply estimates to
guess a different tempo.

This is an overall estimate, with no confidence guarantee. Half-time, double-time
and other rhythmic ambiguities can affect it. Variable-tempo tracking and
beat-phase synchronization remain outside the package. The application owns any
visual speed limits and unavailable-result fallback. Invalid native operations
throw `SoundTouchBpmException`; disposing is idempotent and further use is rejected.

## Build and redistribution

The hook uses pinned `hooks`, `code_assets` and `native_toolchain_c` APIs already
present in the parent application. Windows requires the Visual Studio C++ toolchain
used by Flutter. It builds C++17 with exceptions enabled, float samples and no
OpenMP. The code asset is `package:soundtouch_bpm/soundtouch_bpm`.

SoundTouch and this thin wrapper are LGPL-2.1-or-later. Keep the DLL separately
replaceable by an interface-compatible modified build. Include the package
`LICENSE`, copyright/use notices, and corresponding source with the wrapper and
hook when distributing the library. `soundTouchLicense` exports the notice and
license text for the application's license registry. See `UPSTREAM.md`.