# Upstream source and local patch

- Package: `audio_metadata_reader` 1.8.1
- Source: <https://pub.dev/packages/audio_metadata_reader/versions/1.8.1>
- Repository: <https://github.com/ClementBeal/audio_metadata_reader>
- License: MIT; the original copyright and license are preserved in `LICENSE`.

`lib`, `pubspec.yaml` and `LICENSE` were copied from the published 1.8.1 package. The local package
uses the same dependency constraints. Shizuku invokes only the read operations.

The local source modifications are:

`lib/src/utils/buffer.dart`:

- Reject negative reads and declarations larger than the remaining file before allocation.
- Limit a single materialized read to 16 MiB and cumulative materialized reads to 64 MiB.
- Share the cumulative budget across buffers using the same `RandomAccessFile`, including nested
  ID3 and trailing APE parsing. The weak association expires with the reader.
- Apply the same cumulative budget to byte-at-a-time MPEG scanning.
- Reject seeks and skips outside the file. Skipped audio bytes do not consume allocation budget.

`lib/src/parsers/containers/mp3.dart`:

- Read consecutive ID3 headers through the shared Buffer budget and stop after 128 leading tags.
- Limit MPEG frame resynchronization to a 1 MiB window after the declared leading tags.
- Check a 500 ms work deadline on each consecutive-tag iteration and every 4 KiB of frame search.
  These cooperative checks bound parser loops; they cannot interrupt a synchronous operating-system
  file read while it is in progress. Well-formed ID3 payloads are skipped by their declared length,
  so large legitimate tags do not consume the frame-search window.
- Reject a breached limit with `MetadataParserException`; the read entrypoint still closes the
  file in `finally`, and the application maps the failure to an individual inspection issue.

The limits apply to parser input and do not claim a 64 MiB total process footprint: decoded strings,
base64 values and parser collections have their own bounded expansion. The application additionally
limits retained artwork bytes and verifies PNG/JPEG dimensions before handing it to Flutter.

The package previously allocated from an untrusted tag length before attempting the corresponding
file read. A wrapper around `RandomAccessFile` therefore could not intercept the allocation in time.
The regression inputs in `test/fixtures/audio_metadata` exercise oversized ID3 and FLAC declarations;
adapter tests also cover the per-read and shared cumulative limits using generated sparse files.
Generated MP3 fixtures cover a 129-header stream, a 2 MiB invalid frame prefix, source preservation
and file release after rejection. A valid multiple-tag fixture retains its first tag and timing.

Remove this local copy when a published upstream release provides equivalent pre-allocation,
cumulative and parser-work limits. Restore the hosted dependency and rerun format, malformed-input,
resource-limit and source-preservation checks before removing the patch.
