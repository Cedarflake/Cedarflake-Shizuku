# R2 basic playback

Status: in progress; backend admission

## Outcome and boundary

Select an imported track and play it in the Windows application. One application owner controls
loading, play/pause, position, seek, independent volume and recoverable failures. Browsing and
Now playing share that owner; navigation does not stop playback. Closing joins the audio backend
before retiring the library and native window.

R1 passed its [exit review](../acceptance/r1-library-foundation.md). R2 admits only the backend
capabilities needed for this workflow. Queue ordering and next/previous policy belong to R3;
restoration to R6; gapless/crossfade, processing and device management to R8-R10; lyrics to R11.
Do not expose unimplemented controls as working actions.

## Current-stage admission

Compare the existing `mpv_audio_kit`, `media_kit` and `flutter_soloud` candidates using their current
primary sources and resolved package contents. Prefer an actively maintained open-source option.
Before integration, check Windows x64 native binaries, wrapper and binary licenses, Flutter SDK
compatibility, file-path handling, command completion, error events and joined disposal. Record the
selected exact versions and material restrictions in an architecture decision.

Use project-owned MP3, FLAC, WAV, M4A/AAC, Opus and Ogg fixtures to establish decoding, duration,
pause, resume, bounded seeking and end-of-track behavior. Existing metadata fixtures can be reused;
add longer synthetic audio only when needed to observe playback and seeking. Default automated
device checks to silent audio and zero application volume. Do not change system volume or devices.

## Implementation sequence

1. Validate the smallest backend integration on the pinned SDK. Inspect the resolved native
   artifacts and notices, then record admission or the specific reason for choosing another candidate.
2. Introduce product-owned track, playback-state and failure values and a backend capability port.
   Keep plugin types and file/decoder errors inside the adapter.
3. Implement the application playback owner and backend adapter. Serialize or supersede conflicting
   operations, reject obsolete state publication, bound pending work, and explicitly retire streams,
   timers and native resources. Retry reopens the selected source after a recoverable failure.
4. Wire track activation to playback. Add the persistent bottom bar with current artwork/title,
   play/pause, position/seek and volume. Seeking shows the user's pending target until committed;
   disabled controls reflect actual loading or unavailable capabilities.
5. Add the accepted Now-playing entry and return path. Cover/title opens it; Back/Escape returns
   to the prior browsing position and restores entry focus. Reuse the same playback state and
   controls. Preserve original text and provide a generic artwork fallback.
6. Join playback retirement with application shutdown. Keep the window open with its existing retry
   operation if retirement fails; navigation and widget disposal cannot orphan a player.
7. Exercise the actual Release workflow, resource lifetime and relevant failure paths. Record
   results and resolve major interaction defects before marking R2 complete or planning R3.

## Owners

| Path | Responsibility |
| --- | --- |
| `lib/features/playback/domain` | Playback values and states |
| `lib/features/playback/application` | Commands, request authority, state and backend port |
| `lib/features/playback/adapters` | Admitted engine, streams, paths and native retirement |
| `lib/features/playback/presentation` | Persistent controls and Now-playing presentation |
| `lib/features/library/presentation` | Track activation and retained browsing context |
| `lib/app/bootstrap`, `lib/app/presentation` | Feature assembly and ordered shutdown |
| `lib/l10n` | Localized playback actions and recovery text |
| `test`, `integration_test`, `test/fixtures` | Meaningful policy, UI and real-device checks |

## Acceptance and exit criteria

- Start a track from the imported library through pointer and keyboard actions. Playback state,
  title, artwork and progress agree across the bar and Now playing; long original titles remain usable.
- Decode every admitted format with known synthetic fixtures. Pause stops position advancement;
  resume advances again; seeking converges to the target within the format/backend tolerance.
  Volume affects only this application. End of track has an explicit state and replay operation.
- Rapid track changes, play/pause and repeated seeks converge to the last accepted intent. Earlier
  loads and callbacks cannot restore stale titles, progress or playback after replacement/close.
- Invalid or missing media produces a reachable retry operation. Restore the same source and retry;
  recover without restarting the application. A failure must not appear as successful playback.
- Navigate to sources and back, open/close Now playing and resize the window while playback runs.
  Preserve playback, browsing context, keyboard access and return focus. Check 200% text scale and
  reduced motion without inaccessible controls or overflow.
- Close during loading and playback; native resources and subscriptions retire and the process exits.
  Check bounded resource use during repeated track replacement and absence of unhandled errors.
- Formatting, analysis, affected behavioral checks, actual Windows integration and Release build
  pass. Verify source hashes remain unchanged. Keep unverified output/device capabilities explicit;
  R2 does not claim R8-R10 qualification.
