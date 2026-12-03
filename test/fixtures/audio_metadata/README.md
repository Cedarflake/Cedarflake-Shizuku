# Audio metadata fixtures

These fixtures contain an original synthetic 480 Hz tone, generated with FFmpeg for this project.
They contain no third-party recording or artwork. The PNG and JPEG are solid 64 × 64 color images
(`#416b85`).
The fixtures may be redistributed with the tests.

Each audio file is three seconds at 48 kHz with two channels. The tagged files contain:

- Title: `星の航路`
- Artist: `Shizuku Fixture`
- Album: `Fixture Album`
- Genre: `Test`

`tagged.flac` also embeds `cover.png` as its front cover. Its PICTURE type was explicitly set to `3`
after generation because FFmpeg's default attached-picture output used type `0` (Other).
`raw.aac` is an ADTS stream whose metadata
is unsupported by the admitted reader. Encoder padding can slightly extend lossy-file timing.

Generation uses FFmpeg's `sine=frequency=480:sample_rate=48000:duration=3` source and `-ac 2`,
with `libmp3lame -q:a 4`, `flac`, `aac -b:a 128k`, `libopus -b:a 64k` and `libvorbis -q:a 4`
for the respective containers. The FLAC cover is mapped as an attached picture. The tests generate
their own untagged WAV, malformed input, ID3 artist distinction and additional FLAC picture in a
temporary directory; they do not require FFmpeg at test time.

`declared_4gib_picture.flac` (87 bytes) and `declared_2gib_id3.mp3` (30 bytes) are intentionally
malformed, project-generated regression inputs. Their declared picture/frame sizes exceed their
actual data. They must fail before allocating the declared multi-gigabyte payload.

Artwork tests also construct a tiny PNG with a forged oversized IHDR, a truncated JPEG marker,
and an unsupported GIF in temporary FLAC copies. These inputs are inspected by their headers only;
the tests do not decode them.
