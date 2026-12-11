# BASS BPM adapter

A synchronous Windows x64 capability for estimating tempo from continuous mono PCM.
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

The build hook downloads the official archives listed in [UPSTREAM.md](UPSTREAM.md),
verifies archive and exact x64 DLL SHA-256 values, and reuses verified hook-cache
files. Only `bass.dll` and `bass_fx.dll` are bundled by `code_assets`.
No binary, compiler, source collection or local installation path is checked in.

Downloads are limited to 4 MiB each, a 15-second connection/stream idle timeout
and a 60-second total deadline. Archive metadata is bounded to 512 entries and
32 MiB expanded size; a selected DLL is limited to 2 MiB. Only the exact member
is read, and its PE machine must be AMD64. An upstream archive replacement fails
the digest check until an explicit dependency update is reviewed.

BASS is resolved before BASS FX, satisfying the latter's DLL dependency.
Both libraries' runtime versions must match the pinned releases.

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
