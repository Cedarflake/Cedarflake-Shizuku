# SoundTouch BPM source

- Upstream: https://codeberg.org/soundtouch/soundtouch
- Release: 2.4.1, tagged 2026-03-29
- Commit: `0047e0b1ecfceb041348579119bf79b73a322a3a`
- Annotated tag object: `b5d0e9ba61871ef135e67bebe3228136da4e8833`
- Archive: https://codeberg.org/soundtouch/soundtouch/archive/0047e0b1ecfceb041348579119bf79b73a322a3a.tar.gz
- Archive SHA-256: `35d404e6e8c2ebd12fb4000da6fadd75c99e37eed2126a04721828c11c0377ec`
- Copyright: Olli Parviainen
- License: LGPL-2.1-or-later, as stated in the source headers.

## Included source

Files under `src/vendor/soundtouch` are byte-for-byte copies from the verified
archive, retaining their upstream paths:

- `source/SoundTouch/BPMDetect.cpp`
- `source/SoundTouch/FIFOSampleBuffer.cpp`
- `source/SoundTouch/PeakFinder.cpp`
- `source/SoundTouch/PeakFinder.h`
- `include/BPMDetect.h`
- `include/FIFOSampleBuffer.h`
- `include/FIFOSamplePipe.h`
- `include/STTypes.h`

Upstream `COPYING.TXT` is copied unchanged to this package's `LICENSE`. No detector
algorithm, constants or DSP source is modified. The package's Dart and C ABI
wrapper code uses the same LGPL-2.1-or-later license.

## Local integration

`src/soundtouch_bpm.cpp` exposes four exception-safe operations around BPMDetect.
It validates finite float blocks, fixes the format to mono/22050 Hz, bounds input
to 90 seconds and rejects reuse after finalization. The Dart wrapper owns the
handle, uses a native finalizer only as a fallback and copies one bounded block
per FFI input. Finalization calls the official `BPMDetect.getBpm()` aggregate
estimator once. Dart accepts finite positive results and otherwise returns null.
The upstream detector accepts results in the 45–190 BPM range. No beat-interval
estimator, harmonic multiplication, DSP modification or extra tempo-range
configuration is introduced. Half-time/double-time ambiguity and variable tempo
remain upstream limitations. The application owns visual speed limits and
fallback behavior. The public native-asset build hook compiles a dynamic library.

The full upstream C wrapper also references time-stretching code. Its BPM input
and result functions lack exception containment; the minimal local ABI supplies
that boundary without changing detection. It does not use the upstream i16
wrapper.

The standalone DLL remains interface-replaceable. Distribution must preserve the
license and copyright notices and provide the corresponding source, including
the local wrapper and build hook. Do not combine these objects into the runner or
add a runtime checksum restriction on modified interface-compatible DLLs.

## Build API evidence

- https://pub.dev/documentation/native_toolchain_c/0.19.6/native_toolchain_c/CBuilder/CBuilder.library.html
- https://pub.dev/packages/hooks/versions/2.2.0
- https://pub.dev/packages/code_assets/versions/2.2.0

`native_toolchain_c` is an official Dart experimental build helper. It is already
an application dependency; the exact version is pinned here to bound API changes.