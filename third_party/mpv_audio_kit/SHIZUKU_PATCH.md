# Shizuku desktop snapshot

Upstream: [mpv_audio_kit 0.8.1](https://pub.dev/packages/mpv_audio_kit/versions/0.8.1)
from the published Pub archive, retrieved through Pub on 2026-12-03.
Repository: <https://github.com/ales-drnz/mpv_audio_kit>.
The package version remains `0.8.1`; this directory is a patched path dependency,
not a new upstream release.

## Scope and provenance

The snapshot contains the original `lib`, `hook`, `windows`, `linux`, `darwin` and `native_common`
directories, `pubspec.yaml`, analyzer options, README, changelog, `LICENSE` and
`LICENSES.md`. Examples, documentation images, other platform implementations and
Web binaries are omitted. The manifest declares Windows, Linux and macOS, removes the omitted
Web asset and screenshot references, and sets `publish_to: none`. Original runtime
dependency constraints are retained. Conditional Dart implementations for other
targets remain in `lib` to keep upstream imports intact; those targets are not
supported by this snapshot.

Upstream code is BSD-3-Clause. Existing copyright headers and the complete license
are retained. Local changes and tests use the same license. Generated filter
documentation retains its upstream FFmpeg notices.

The native artifacts use [libmpv-r29](https://github.com/ales-drnz/mpv_audio_kit/releases/tag/libmpv-r29)
on all three desktops. The asset checksums in [the build hook](hook/build.dart),
release constant and generated license inventory come from
[upstream v0.8.3](https://github.com/ales-drnz/mpv_audio_kit/tree/v0.8.3).
The mpv bindings and native event layouts are identical in v0.8.1 and v0.8.3.
Keep the patched Dart package at 0.8.1. Builds fetch and verify native artifacts. `LICENSES.md` and the retained license-registry sources describe
the notices and source requirements. A distributable still needs the corresponding
native release notices and source availability; the wrapper license does not
replace those requirements.

## Shared desktop media session

The Linux MPRIS and macOS MediaPlayer implementations come from the same
published archive. The hook pins the Linux shared library and the
Darwin framework. Native distribution obligations apply to each build.

`PlayerConfiguration.observeAudioDevices` defaults to true. The Windows playback
client opts out of the redundant `audio-device-list` subscription. Enumeration can
block the first mpv property writes, and the app already observes Windows endpoints
through its own native channel. The selected output and output lifecycle are still
observed. The initialization test in `test/player_disposal_test.dart` compares
the two observation sets. Recheck this opt-out when upstream allows lazy device
discovery or starts enumeration independently of property observation.

Export the existing media-session channel and its metadata and playback snapshots.
Allow callers to opt into platform errors so the application can recover a lost publication.
The default behavior for upstream Player calls is preserved. Shizuku owns a single channel
subscription across backend replacements and paused restoration. Player.setMediaSession
also executes transport commands, which would duplicate application-level handling.

On Windows, `windows/media_session_smtc.cpp` and `windows/media_session_smtc.h`
keep timeline updates on the platform thread and skip six unchanged control
writes on playback updates. Enable, configuration and metadata updates still
publish all controls. A failed publication forces the next update to resend
them. The desktop integration test checks the control count across a seek.
The Windows channel also releases ownership if the initial SMTC acquisition
fails. Missing media components use the unsupported-platform response. Other
creation errors reach the application's existing retry path, including during
paused restoration.
Retire this patch when upstream handles timeline updates and retries equivalently.

## Embedded covers on desktop

The [native reader](lib/src/internals/native_reader.dart) treats
`embedded-cover-art-data` as unavailable before calling libmpv. The r29
patch in `patches/mpv/shared/patch_embedded_cover_art.py` allocates a
standalone `MPV_FORMAT_BYTE_ARRAY` for each successful request.
In the bundled mpv 0.42.0, `mpv_free_node_contents` calls `free_node` in
`options/m_option.c`. Its `node_get_alloc` misses that top-level type.
The allocation outlives the player, including every short-lived tempo decoder.

Shizuku obtains artwork from its catalog and local tag reader for both the UI and
system media. Desktop players in this snapshot therefore report a null embedded
cover. [The native load test](test/native_file_loaded_test.dart) checks the
property requests at the FFI boundary. Before restoring the upstream read,
verify byte-array ownership in the replacement library and repeat the
[paired playback check](../../docs/acceptance/playback-stability.md#embedded-cover-memory).

## Seekable IMA ADPCM WAV

Linux and macOS use FFmpeg's IMA WAV decoder added in r29. The metadata
reader computes the duration from complete blocks and any final sample count.
Windows retains the existing read-only `mak-ima` stream via
[libmpv's stream callbacks](https://github.com/mpv-player/mpv/blob/v0.42.0/include/mpv/stream_cb.h).
[Windows ACM](https://learn.microsoft.com/windows/win32/api/msacm/nf-msacm-acmstreamconvert)
decodes one independent IMA block at a time. The stream maps byte seeks to
compressed blocks and presents a PCM WAVE header with the actual sample count.
The scan probe verifies the first block with that same decoder. Input is bounded
to ordinary local RIFF files, mono or stereo, with complete 4-bit IMA blocks
and a PCM representation that fits a 32-bit RIFF length. The callback owns its
read-only file, ACM stream and block buffers until libmpv closes the stream.
No temporary audio, second audio device or additional redistributable is used.

## PCM input for transitions

[The worker reader](lib/pcm_reader.dart) uses the bundled libmpv bindings and
the [same IMA callback](lib/src/internals/ima_wave_stream.dart) as normal playback.
It reads one absolute local source, with secondary files and external references
disabled. Route the [untimed PCM writer](https://github.com/mpv-player/mpv/blob/v0.42.0/audio/out/ao_pcm.c)
to a per-decoder, single-instance [inbound pipe](lib/src/pcm/windows_pcm_pipe.dart)
with a random name and remote clients rejected on Windows. On [POSIX](lib/src/pcm/posix_pcm_pipe.dart), use an anonymous pipe through
`/dev/fd` on Linux and a private FIFO under the app container on macOS.
The FIFO name is unlinked at close. Audio never goes to disk.
The worker reads available whole
stereo frames, drains buffered data at EOF, and disconnects the pipe before
joining the decoder so a blocked writer can retire. No temporary file or extra
audio endpoint is created.

The package supplies frames to the [playback adapter](../../lib/features/playback/adapters/mix/playback_mixer.dart).
The application owns scheduling and mixing. The [PCM source](lib/src/pcm/pcm_source.dart)
lends a single writer to the mix isolate so UI work cannot interrupt the stream.
The writer uses the bundled library's existing buffer and write calls. It checks
whole frames and treats a short write as terminal. The output player retains
ownership of closing, aborting and releasing the source. Retire these changes
when the admitted backend provides equivalent local, cancellable two-input
playback with one mixed analysis tap and a shared clock.

## Library inspection

The library worker uses `lib/library_probe.dart` to inspect absolute local paths with the same
bundled libmpv. The probe disables video, secondary files and external references, uses
untimed null output and reads end-file events. It checks the first 80 ms by default.
A separate, time-limited mode measures a suspect file's end position. Inconclusive probes
remain distinct from confirmed unsupported audio. The scan owner disposes both handles.

The probe and the PCM reader disable automatic cover, audio and subtitle discovery
together. Disabling video display alone still allows mpv to
[search the parent directory](https://github.com/mpv-player/mpv/blob/v0.42.0/player/loadfile.c#L1033-L1039)
for each input. The library metadata reader handles embedded artwork independently.

For read-only song information, `LibraryProbe.describe` opens an isolated paused client,
reads the selected audio track's demuxer properties at file load and releases each property
string and the client. It shares the local probe restrictions and three-second event budget.
No stream properties are inferred from the current player's output device.

## Disposal patch

The upstream implementation can finish `Player.dispose()` while a detached retry
still owns the native core. It also logs and suppresses failure to run
`mpv_terminate_destroy` in another isolate. This snapshot changes retirement,
Windows plugin teardown and the supporting integration boundaries:

- `player_base.part.dart`: concurrent callers share one attempt; a failed attempt
  clears the cached future so an explicit retry can proceed. A successful attempt
  stays cached. Normal player operations remain disabled once disposal starts.
- `player_teardown.part.dart`: the disposer owns initialization interruption and
  normal shutdown. Unconfirmed event-isolate or hook-worker exit throws
  `TimeoutException`; destruction is never attempted while either may access the
  handle. There is no detached fallback. Pending native client requests are closed
  after the event bridge stops forwarding replies. The stop request is not sent
  again on retry. A completed native destroy is recorded before later cleanup, so
  a later failure cannot free the handle twice. Owned-entry release futures are
  retained, including errors, rather than silently dropping a failed release.
- `player_init.part.dart`: an interrupted initialization returns its session to
  the waiting disposer; it no longer starts a separate cleanup operation.
- `native_backend.dart`: ownership is recorded as soon as the init worker hands
  over a handle, before main-side library/client setup. Failed initialization can
  therefore still be joined safely. Request stop and client close tolerate absent
  setup. Native destruction shares one future, retains its handle after failure,
  and clears ownership only after the native call completes.
- `library_loader.dart`: isolate-spawn and library-load failures from the off-main
  destroy reach the caller. The function does not substitute logging for success.
- `mpv_session.dart`: documents the failed-start and retry contract.
- `player.dart`: a test-only session constructor permits deterministic lifecycle
  checks without decoding audio.
- `mpv_audio_kit.dart`: export the existing idempotent `registerLibmpvLicenses`
  entrypoint. Shizuku registers native notices before `runApp`, without
  initializing libmpv or constructing a player.
- `windows/CMakeLists.txt`: compile the UTF-8 sources explicitly as UTF-8 with
  MSVC. The upstream default interpreted comments in code page 936 and failed
  this host's warning-as-error build with C4819.
- `windows/media_session_channel_win.*` and registration entrypoints: retain the
  registrar-owned core messenger and unregister channel handlers only while it
  is available. Flutter invalidates the messenger before destroying plugins;
  calling `SetMethodCallHandler` then dereferenced the retired engine during
  actual Release exit. Hub ownership is detached in both cases.

No timeout is placed around an already-started `mpv_terminate_destroy` call: a
timeout cannot prove the native call stopped and must not start a second free.
The joined future remains pending until that call returns. The bounded event/hook
waits preserve their existing two-second limits. Fatal VM/native failures are not
treated as recoverable Dart disposal errors.

Shizuku owns system media publication outside the player. Retire that channel
before the listening session. Verify media commands on an interactive desktop
separately from the headless native playback checks.

## Regression coverage and replacement

`BandProcessor.process` additionally accepts an optional `onSpectrum` callback.
The public snapshot API discards intermediate FFTs within a tap update, which loses
the short onset intervals needed by adaptive playback motion. The callback exposes
the existing FFT results with sample-relative end timestamps after the same overlap
deduplication. No FFT, windowing or default snapshot behavior is replaced; callers
without a callback retain their allocation behavior. `test/band_processor_test.dart`
checks per-hop timing, overlap deduplication and compatibility with the snapshot API.
Recheck or remove this extension when upstream exposes equivalent per-hop spectra.

`test/player_disposal_test.dart` covers concurrent joins, confirmed event-worker
exit, hook-worker waits, client-close failure, destroy failure and retry,
initialization interrupted by disposal, failed initialization, and propagation
of an actual off-main library-load error. It does not load a decoder or play audio.

Run from the Shizuku root after resolving the path dependency:

```powershell
flutter test third_party/mpv_audio_kit/test
```

The application acceptance record owns execution results. These tests alone do
not qualify native packaging or actual Windows disposal; normal playback, loading
shutdown and repeated track replacement must also be exercised against the pinned
library on the selected Flutter SDK.

Remove this snapshot when a pinned upstream release provides joined native
disposal, failure propagation, safe explicit retry and engine-safe channel teardown,
and passes these lifecycle
regressions plus the application's Windows acceptance. Compare the retained files
against that published archive, restore the hosted dependency, and preserve the
appropriate native notices and artifact pins. Do not carry this patch forward
without rechecking changes to initialization, event workers and handle ownership.
