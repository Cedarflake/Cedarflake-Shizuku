# BASS BPM adapter

A synchronous tempo estimator for continuous mono PCM on Windows x64, Linux
x64/arm64 and macOS arm64/x64.
The application owns decoding, its serial worker, cancellation, caching and animation policy.

```dart
import 'package:bass_bpm/bass_bpm.dart';

final bpm = analyzeMono(samples, sampleRate: 22050);
```

Input must contain finite float samples at 22,050 Hz and no more than 60 seconds
(1,323,000 frames). Empty input or an unavailable estimate returns null; invalid
input throws before acquiring native resources. Native operation errors expose
`BassBpmException.operation` and `code`.

Run on one worker isolate and join any in-flight call before retiring that worker.
The call is synchronous and cannot be interrupted midway by a Dart cancellation
message. It initializes the BASS no-sound device, uses an in-memory float WAV and
a decode-only stream, then releases BPM state, the stream, device and allocation.
It does not play audio, access source files or apply automatic BPM doubling.
Device 0 is reserved for this adapter; an already initialized device is rejected.

The estimate uses BASS FX's supported 40–320 BPM range. Metrical ambiguity and
variable-tempo material remain upstream limitations. No whole-song tempo claim
or beat-grid accuracy is implied by a 60-second estimate.

## Native assets

The build hook downloads the [pinned official archives](UPSTREAM.md), verifies
the archive and selected library digests, then reuses verified per-ABI files.
Only BASS and BASS FX for the target ABI are bundled by `code_assets`.
No binary, compiler, source collection or local installation path is checked in.

Downloads are limited to 4 MiB each, a 15-second connection/stream idle timeout
and a 60-second total deadline. Archive metadata is bounded to 512 entries and
32 MiB expanded size. A selected library is limited to 2 MiB. An upstream archive
replacement fails the digest check until an explicit dependency update is reviewed.

- Windows checks the AMD64 PE header and retains the existing DLL names.
- Linux checks the 64-bit ELF type and target machine. Keep `libbass.so` and
  `libbass_fx.so` together so the latter can resolve its `$ORIGIN` dependency.
- macOS uses Xcode's `lipo` to extract one verified slice per target. Flutter
  combines the slices requested by the build, rewrites the matching `@rpath`
  dependency and packages both frameworks.

The two original `@Native` asset IDs are logical keys across all targets.
The adapter resolves BASS before BASS FX and checks both runtime versions.

## Distribution

BASS is free for qualifying non-commercial use. Commercial products require
the applicable BASS licence; it is proprietary and is not covered by the
application's own source licence. BASS FX permits commercial use with credit.
This package does not change the application's licence or purchase a BASS licence.

Preserve [licenses/bass.txt](licenses/bass.txt) and
[licenses/bass_fx.txt](licenses/bass_fx.txt) with distributed notices. The exported
`bassLicense` and `bassFxLicense` strings contain the relevant original licence
and credit text for the application's licence registry. Full upstream text is
retained in `licenses/`; version and release details are in [UPSTREAM.md](UPSTREAM.md).
