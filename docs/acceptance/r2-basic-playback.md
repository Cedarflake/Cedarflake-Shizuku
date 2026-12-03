# R2 basic playback acceptance

- Date: 2026-12-03
- Result: passed for basic single-track playback on the Windows x64 development host
- Toolchain: Flutter 3.51.0-1.0.pre-357, revision
  `06f1c24345a29b26fc388ca8072f2b03a36a4d82`, Dart 3.15.0-177.0.dev

## Scope

[ADR 0004](../architecture/0004-basic-playback.md) owns backend selection and resource lifetime.
The implemented workflow connects imported tracks, one application playback owner, a persistent
control bar and Now playing. It includes pause/resume, exact seek, application volume, completion,
failure recovery and joined shutdown. The scoped implementation plan preceded implementation;
its completed requirements are retained here and in the architecture owner.

## Executed checks

| Check | Observed result |
| --- | --- |
| Full unit/widget regression | 86 tests passed, including 12 playback-controller, four playback-interface and eight vendored lifecycle tests. |
| Request authority and recovery | Controlled tests passed for latest selection/seek, stale callbacks, failure during a pending command, retry during cleanup, completion during seek, volume-before-open supersession and retryable shutdown. |
| Vendor disposal | Concurrent close joins, failed worker waits, client-close and destroy failures, explicit retry, initialization interruption and an actual off-main library-load failure passed. |
| Real Windows format checks | MP3, FLAC, WAV, M4A, raw AAC, Opus and Ogg opened through the production adapter. Position advanced, pause stopped advancement, resume continued, midpoint seek converged within 350 ms and seeking near the end reached completion. Paths included Unicode, spaces, `#` and `%`. |
| Integrated Windows workflow | A real SQLite catalog imported seven synthetic tracks. Track activation, the shared bar/page, pause/seek, Escape return focus, source navigation, 720 x 560 layout at 200% text scale and reduced motion passed without a framework exception. |
| Integrated failure and lifetime | Invalid media produced a typed failure; restoring a missing file and retrying recovered. Six sequential backend replacements and retirement during a new load completed. Fixture bytes remained unchanged. |
| Interface regression | Four tests passed for scaled navigation and focus, keyboard seek, modal volume interaction, interrupted transitions and failure retry. They passed again after making the Now-playing entry an explicit accessible button. |
| Release interaction | The native folder picker imported two generated silent files into an isolated catalog. FLAC title, artist, album and artwork displayed correctly. Pause, seek to 0:59 of 2:00, resume, application-volume changes, Now-playing entry, Back/Escape and source-page return worked. Playback continued across navigation. |
| Release accessible entry | Windows accessibility inspection exposed the current title/artist and Now-playing action as one enabled button, separate from the library and sliders. |
| Release process shutdown | After the Windows plugin teardown fix, closing during FLAC playback through the custom button returned exit code 0. A separate launch playing WAV exited with code 0 through Alt+F4. Both logs contained no unhandled exception. |
| Native notices | Before the first playback in a fresh process, About opened the license page and the FFmpeg entry displayed its native license texts. |
| Artifact identity | Release `mpv_audio_kit.dll` matched the retained hook's SHA-256: `1b3d4a9711d03bb1e02c4db784acd1b56caec0512282ef8ab50f9a33638c0f66`. |
| Source integrity | Both Release acceptance files retained their original SHA-256 values after playback. Source music and artwork were not modified. |
| Build and analysis | Release built successfully. Flutter analysis reported no issues; application/test formatting and whitespace checks passed. |

The seven-format integration ran at zero application volume. Release interaction used generated
silent audio. These checks exercise native decoding, transport and output initialization, not a
listening assessment of sound quality or a physical-device compatibility matrix.

## Defects resolved before exit

- Retry arriving during failure cleanup could leave the newest request waiting. The same drain
  completion now includes the pending retry, with a controlled regression test.
- Late native command results could overwrite failure or completion state. Generation, failure
  and completion checks now retain the authoritative outcome.
- Native retirement could finish before a detached destroy or suppress an off-main failure.
  The [vendor patch](../../third_party/mpv_audio_kit/SHIZUKU_PATCH.md) makes that lifetime joined
  and explicitly retryable.
- MSVC interpreted vendor UTF-8 comments using the host code page and failed with C4819.
  The plugin target now explicitly uses UTF-8.
- Actual Release shutdown initially crashed in `FlutterDesktopMessengerSetCallback`. Symbol
  resolution and the pinned engine source showed that the engine invalidates the messenger before
  invoking plugin destruction. Guarding handler removal by messenger availability fixed both
  actual close paths. Earlier crashing runs are excluded from the shutdown acceptance result.

## Stage exit review

The R2 exit conditions passed: track entry and controls are integrated, asynchronous requests have
one owner, failures have reachable recovery, original media is preserved, navigation and accessible
controls remain usable, and native retirement completes before successful process exit. No known
major R2 interaction defect remains. R3 playback-session planning may proceed.

Queue policy, next/previous, shuffle/repeat, state restoration, transitions, effects, output-device
selection and lyrics retain their roadmap stages. Physical USB/Bluetooth changes, long-playback
budgets, clean Windows installations and distribution/source-material checks remain R10/R14/R15
qualifications. No Git remote is configured, so hosted CI has not run.

## Reusable acceptance

Run the pinned SDK commands serially from the repository root:

```powershell
flutter test test third_party/mpv_audio_kit/test/player_disposal_test.dart
flutter test integration_test/playback_flow_test.dart -d windows
flutter build windows --release
```

For an affected native lifecycle change, also launch Release with `SHIZUKU_DATA_DIRECTORY` pointing
to a separate scratch catalog. Import synthetic audio, exercise the shared controls and return
paths, then verify process exit codes through both the custom close button and Alt+F4. Recheck
shutdown during loading and the source hashes. A passing integration harness alone does not
exercise the real runner's plugin-destruction callback.
