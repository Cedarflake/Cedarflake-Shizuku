# ADR 0004: Basic playback and native retirement

- Status: Accepted
- Date: 2026-12-03

## Context and drivers

R1 supplies the persistent local catalog. R2 needs one Windows x64 playback
workflow with pause, seek, volume, completion and error recovery. It must preserve
the application's pinned Flutter SDK, keep native work off the UI isolate, and
retire resources before replacement or shutdown. Prefer maintained open-source
components with usable playback events and verifiable native artifacts.

## Decision

### Desktop media control

SystemMediaBinding publishes the active track after restoration, before a decoder exists.
DesktopSystemMedia uses the existing plugin channel for Windows SMTC, Linux
MPRIS and macOS MediaPlayer. The automatic
player integration would handle the same commands and bind the session to one decoder.
Only the application session executes transport commands. The adapter sends metadata
when it changes, anchors the timeline on seeks and state changes, and refreshes it every
five seconds during playback. A pending update absorbs intermediate clock changes.
On Windows a failed first publication releases session ownership. Retry transient
initialization failures, and stop trying when the host lacks the media components.
Retirement cancels retries, joins in-flight work and disables the channel.
See the [Windows SMTC guide](https://learn.microsoft.com/en-us/windows/apps/develop/media-playback/system-media-transport-controls)
and the [local patch](../../third_party/mpv_audio_kit/SHIZUKU_PATCH.md).

### Audio engine

Use the patched desktop snapshot of `mpv_audio_kit` 0.8.1 at
`third_party/mpv_audio_kit`, including the joined-disposal patch, behind
`PlaybackBackend` for R2. The application owns
track selection, command ordering, failure recovery and presentation state.
Engine types, decoder events, local-file URIs and native lifetime stay in the
adapter. The application uses the [shared Windows toolchain](0002-windows-foundation.md).

A selection opens a new backend unless the current output can mix the requested
occurrence. Replacement first joins the old backend's retirement, then creates
the next one. Requests arriving during that
work replace the pending selection; they do not create an unbounded queue of
players. Generation checks prevent an obsolete operation or event from
publishing track information. Seek and transport commands converge to the most
recent accepted intent. A failure cannot be overwritten by a late command result.

Use one command loop. After each acknowledgment, honor a pending pause first.
After a volume acknowledgment let a waiting seek proceed before another nonzero
volume change. An explicit mute still takes priority. Apply processing, volume
and seek before starting playback. Publish a confirmed
end before waiting for unrelated work on the outgoing track.
Backend generation and seek revision guard different lifetimes. A seek on a
live backend invalidates an older seek without invalidating the whole backend.
Publish the shared retirement future before announcing closure to observers.

Opening is paused and the application volume is applied before playback begins.
System play and pause commands can change the pending start intent. A failed
open after a pause must not start a different song. Windows already supplies
device changes through the native endpoint monitor, so the playback client skips
mpv's duplicate list enumeration while retaining output selection and failure events.
Shizuku resolves playlist entries before opening them. Use the same local
`lavf` demuxer as the library probe for playback, calibration and tempo analysis.
This avoids the native directory and playlist probe's fatal allocation path.
Check [available commit](https://learn.microsoft.com/en-us/windows/win32/api/sysinfoapi/ns-sysinfoapi-memorystatusex)
before optional work. Defer tempo analysis and successor preparation before
refusing a new primary decoder. Leave active playback and its live wave intact.
Use exact seeking and disable libmpv's silent null-output fallback: failure to
open an output must produce a recoverable playback error. Application shutdown
joins playback before closing the library and native window. Failed retirement
retains ownership for the existing shutdown retry action.

### Overlap output

The [pinned build](../../third_party/mpv_audio_kit/SHIZUKU_PATCH.md#pcm-input-for-transitions)
provides a live PCM source. Its single input is the application mix. This keeps
occurrence-aware seeks, replacement and one waveform tap on the same clock. Keep native file playback for the default
path. When opening with crossfade enabled, use one mpv live PCM entry across tracks,
including sequential album tracks. This path converts both inputs to stereo float
at 48 kHz. It shares the player's output device, rate, pitch correction, wave tap,
EQ and volume. Limit the sum once after EQ, even when EQ is disabled.

Bind ReplayGain and limiting to the actual source until it retires. A preference
change during direct playback withdraws only an uncommitted, non-continuous
successor. The next ordinary EOF can open the mixer. Keep any native handoff
already in progress. A running mixer can set future overlap to zero without
reopening the current song. Switch paths on a confirmed pause or a new open,
preserving the latest seek. Buffering and transient pause reports during a seek
do not establish a safe boundary. Keep both inputs through the final audible
overlap frame, even after the displayed song changes.

The domain caps the overlap in media frames using the selected rate and both
durations. The adapter owns one mix worker with at most two untimed local
decoders. Apply ReplayGain to each input before mixing. Read ahead only near the
seam and bound the tail by the maximum overlap and preparation margin.
Verify four times the proposed overlap against
actual decoded frames, capped at 96 seconds of the next file at 2×. Keep at
most 32 occurrence markers for clips shorter than an output buffer and validate
them against the session when the queue changes. Pausing stops the clock and
further production once the bounded buffer fills.

The mix worker writes directly into the live PCM source. It checks native demand
before each block, targeting 80 ms at the current rate ahead of mpv's output
buffer. While that reserve is full, the worker can drain short decoder reads
without advancing either source. After a seek, mpv may consume a burst of PCM
in advance. Only automatic transitions may use this extra preparation time,
estimated conservatively from submitted frames, elapsed time and the highest
rate since opening. Leave a reserve for uninterrupted output and shorten the
overlap if the verified inputs are still too short.

Neither supply nor a prepared transition waits for a UI frame, a timer
on the UI isolate or a position event. Send the session timestamped markers for
occurrence, blend and length changes. The session owns approval of successors
and the player owns the source lifetime.

Only the output timestamp commits the next queue occurrence. Split the mixed
stream at equal gain and map that frame to the incoming file's elapsed position.
Keep the wave analysis continuous while remapping its timestamp. A seek discards
pending samples and reopens the displayed source at its own position. An edit
invalidates an obsolete incoming source, including already queued samples.
Windows uses a private named pipe. On Linux, mpv opens a process-local pipe
via `/dev/fd`. macOS uses a mode 0600 FIFO inside the app container so the
sandboxed writer only opens a path owned by the application. The worker reads
only complete, available frames. Close the pipes and join the worker before
releasing the output player.
A replacement must preserve sample continuity, clock alignment, cancellation and
resource bounds under changes of rate, queue, audio processing and endpoint.

## Volume preferences

PlaybackController owns a PlaybackVolume instance for the current and last nonzero levels.
VolumePreferenceStore isolates persistence; the native adapter reuses the admitted nativeapi
Preferences scope and stores both levels in one value. Construction restores them before any
external-file activation can open audio. Missing or invalid data uses the initial default.
Changes take effect immediately and coalesce into a save after 250 ms without another change.
Controller retirement cancels the timer and saves the latest value before native window close.
A rejected write retains the current level, reports a diagnostic and retries on the next change
or retirement. Playback continues during a preference write failure.

The separate audio settings value includes named EQ presets. On Windows,
nativeapi 0.6.3 writes the full value but its reader has a 4096-byte buffer.
Read the existing registry string in that same scope with a size query and
a bounded retry, up to 1 MiB including the terminator. Escape non-ASCII JSON
characters on write so names survive the native code page. A missing value
permits first-run defaults. An unreadable or malformed value blocks writes
for the session to preserve the saved settings.

## Application-owned playback session

`PlaybackSession` owns queue policy. The library supplies an opaque source key for a
group and its optional search scope, a playlist ID or a personal list. Persist the
key separately from the display name. Keep it through queue edits, discard it on
clear or replacement and leave it unset on older cursors.

The session keeps one [playback schedule](../../lib/features/playback/domain/playback_schedule.dart).
It owns occurrence IDs, displayed and original order, priority, failed entries and
visit history. Select the next occurrence there for both prefetch and completion.
Only a committed selection consumes priority. Record the preceding visit when
the selected occurrence starts playing. The session owns asynchronous selection,
list identity and whether a checkpoint may be written. The schedule holds no
backend, catalog or listeners.

For automatic transitions the session may prepare one successor
on the current backend. The native playlist mirrors only that decision. Edits invalidate the
occurrence token, including when two entries point to the same file. The adapter confirms
the incoming token at the native playback restart or the mixed output's crossover.
Only then does the session advance its cursor and listening history. A missing,
failed or stale preparation returns control to normal queue selection. A pending
order change cannot persist the old playing source with the new queue.

`PlaybackAudio` owns the global rate, pitch, crossfade, loudness, preferred output and equalizer
preferences. The effective output determines the calibration and optional per-device EQ.
The controller serializes their application with seek, pause and replacement. Media time
remains authoritative. Only interpolation between samples and conversion of output latency
to a media position use the playback multiplier.

An automatic route with no identified endpoint uses the global EQ and no
device correction. Never assign the first enumerated speaker as a default.
From the first output configuration onward, the output error and device change
can arrive in either order, including while the file opens. Allow up to two
seconds between the events. Release the failed backend and reopen at the latest
requested position only after a confirmed replacement with playback still
requested. A pause parks the track and prevents a failed read from advancing
the queue. Retry the same occurrence at the requested position, subject to the
file identity check. A new selection supersedes the handoff. A timeout or a failed
replacement leaves a retryable error. Arm recovery again only after the
replacement opens successfully, with fresh route evidence.

The adapter keeps the waveform tap before the ten EQ bands. Floating-point bands preserve
headroom between boosts and the limiter, including for integer input. With protection enabled,
the limiter applies input gain before limiting, with automatic makeup gain disabled.
Without protection, mpv applies preamp gain independently of the user's volume.
Automatic compensation subtracts the peak boost of the combined one-octave
[peaking filters](https://www.w3.org/TR/audio-eq-cookbook/) from manual trim.
Use the decoded sample rate (48 kHz before discovery) and exclude bands at or
above Nyquist. Recalculate when a prepared track changes the source rate.
This estimate covers the steady-state response. The limiter still handles transients.
The EQ controls retain the Material slider's input and semantics. Its default secondary
segment only extends toward the maximum, so the track shape directs that segment
toward zero for both cuts and boosts.

| Owner | Responsibility |
| --- | --- |
| `PlaybackSession` | Queue selection and edits, shuffle/repeat, bounded visited history, collection loading/retry, completion handoff and media-failure traversal. |
| `PlaybackController` | One backend lifetime, serialized replacement and commands, latest transport/seek intent, actual output state and joined native retirement. |
| Application bootstrap | Create the library, playback controller, session and activation owners; connect entrypoints and join shutdown before native window close. |
| Playback presentation | Render shared state, return keyboard focus, own supporting-panel/notice lifetimes and submit actions to the session or controller. |

Library selection uses the complete ordered collection displayed at selection time.
[LibraryQueueCommands](../../lib/app/library_playback.dart) resolves IDs against the
current catalog for playback, retry, play-next and append. Filter unavailable songs
without changing the order or merging duplicates. Saving an existing queue to a
playlist retains the queued paths and file identities for the collection check.
A queued song that moved resolves its updated path on the next selection. The current audio
and queue occurrence order are preserved. The session enforces the 100,000-entry
limit for collection replacement and insertion. Oversized inputs fail explicitly without truncating
or replacing the existing queue. Only a collection failure notice can retry its
load request. Dismissal, a new selection, a queue edit, a newer playback failure
or retirement invalidates that context. The transport retries the failed audio
independently. Capacity failures require a changed request.

`QueueEntry.id` identifies a queue occurrence independently of catalog ID and path, so duplicates
can be edited independently. Entries keep their identity when reordered. Queue snapshots expose
the actual upcoming order; the current source can outlive its removed entry. Removing or clearing
therefore detaches the queue cursor without retiring current audio. A detached source is not
revived by repeat-one. Previous prefers up to 1,000 actual visits. When history runs out, it
searches backward from the current position or the detached cursor, skipping failed entries
without counting unplayed tracks as visits.

Selection and load revisions reject obsolete collection results and deferred completion work.
Queue edits invalidate pending collection reads; automatic handoff consults the current order.
Consume each terminal event once and defer handoff outside the engine's synchronous listener
notification. Reordering must reject a drag result when its source queue structure has changed.
Position ticks do not republish queue snapshots. Playback intent and acknowledged commands remain
separate from actual output, which is supplied by backend events.

Only missing-file and invalid-media failures enter automatic skip traversal.
Resolve known offline entries against the current catalog without opening a decoder
for each one. If all candidates are offline, probe one to retain explicit retry.
Previous traverses visits before displayed order and keeps its direction after
a failed open. Count skipped occurrences once, even across a history fallback.
Track failed entry IDs so repeat modes cannot retry the same failing entries indefinitely.
Output, backend startup and other operation errors remain recoverable stopped states. Explicit
retry or selection can attempt a failed source again. The [interaction contract](../product/interaction.md#playback-queue-and-feedback)
owns notice placement, row actions and failure wording/colors.

## Session recovery and history

`PlaybackRecovery` serializes writes to the [catalog](0003-local-library-storage.md#personal-collections).
The worker stores occurrence IDs, song tokens, base and shuffled order separately from the
cursor. An unchanged order needs only a cursor update. Capture transport transitions, edits
and a five-second checkpoint during playback. Coalesce pending writes and keep the previous
transaction intact on interruption. Include a detached current song and its successor slot.
Hold the previous checkpoint during a pending manual mix. If seeking or removing
the target cancels it, checkpoint the audible song and the edited order together.
Keep temporary auditions out of the saved session on either side of a handoff.

Restore only while the session has no newer selection. Resolve saved tokens against the
current catalog and restore the transport paused. Defer opening and seeking until Play.
A verified move keeps the offset. A different physical file at the same path starts at zero.
An explicit tag save can change the file identifier. Update the stored cursor with the
catalog row and recognize delayed checkpoints from the edited revision of the same song.

`ListeningMeter` measures elapsed output time independently of media position. Keep progress
and qualification flags in the cursor. `ListeningHistory` serializes qualification events
and bounds pending delivery to 256 events. The worker records the counted pass with the
total so a retried event cannot add a second play. The [history rules](../product/personal-library.md#home-and-history)
define the thresholds.

After a rejected write each writer retries after 1, 5 and 30 seconds, even while
paused. Retry only the latest checkpoint and keep listening events in order.
After those delays a new event, reconnection or shutdown can still trigger a write.
Successful writes reset the delay. Reconnecting and closing cancel pending timers.

External activation captures the regular session before starting temporary playback.
A later external file replaces the temporary song. The next in-app selection establishes
a regular queue. Activation without a file preserves playback.

Bootstrap rejects activation before closing. It retires playback observers,
captures the final checkpoint and seals session input before awaiting any writes.
Both writers and the playback session finish before the library retires.
Session retirement invalidates pending work and joins `PlaybackController.retire()`.
Bootstrap owns controller disposal. Failed engine retirement remains retryable through
the window close workflow.

## Dependency admission

| Candidate | R2 evaluation |
| --- | --- |
| [`mpv_audio_kit` 0.8.1](https://pub.dev/packages/mpv_audio_kit/versions/0.8.1) | Audio-specific libmpv wrapper with typed position, seek, completion and output events. Its native build hook fixes the artifact and SHA-256. Current SDK constraints resolve with the application. Selected subject to the Windows checks below and the retirement patch. |
| [`media_kit` 1.2.6](https://pub.dev/documentation/media_kit/latest/media_kit/NativePlayer/dispose.html) | Provides the needed controls, but its published native dispose schedules destruction after five seconds without awaiting it. Switching would not resolve joined retirement. Its separate Windows audio artifact also needs independent license and packaging admission. |
| [`flutter_soloud` 5.4.3](https://pub.dev/packages/flutter_soloud/versions/5.4.3) | Actively maintained alternative. Long music needs disk loading, separate source/voice ownership and position polling. Its [Xiph Windows prebuild](https://docs.page/alnitak/flutter_soloud_docs/get_started/xiph_libs) also needs an explicit artifact pin. These add work to the current workflow. |

The selected wrapper is BSD-3-Clause. The desktop audio libraries use the
LGPL-3.0-or-later build from
[`libmpv-r29`](https://github.com/ales-drnz/mpv_audio_kit/releases/tag/libmpv-r29)
(mpv 0.42.0 and FFmpeg 9.0.3), with artifact hashes in the retained build hook.
The preserved [native license inventory](../../third_party/mpv_audio_kit/lib/src/internals/libmpv_licenses.dart)
records each native build's components, source hashes and build-script revision.
Each component retains its own license and notices. The [upstream licensing
record](../../third_party/mpv_audio_kit/LICENSES.md) and [build documentation](https://github.com/ales-drnz/libmpv-scripts#licenses)
describe the native library's notice, corresponding-source and replacement
requirements. Preserve them for distribution; no native binary is committed to
the repository.

Application bootstrap registers native license texts in Flutter's `LicenseRegistry`
before `runApp`, without creating a player or initializing libmpv. The package's
`ensureInitialized` reuses that idempotent registration. Distribution still requires the
matching source/build materials and verification that a compatible modified
dynamic library can replace the bundled one. R2's backend selection does not
complete that package-level review.

## Joined-disposal patch

Upstream 0.8.1 may finish `dispose` while a detached retry still owns the native
core. Its off-main destruction helper also suppresses failures. A Windows-only
source snapshot under `third_party/mpv_audio_kit` makes native retirement awaited,
reports unconfirmed worker termination, and retains safe explicit retry state.
Successful native destruction cannot run a second time. Initialization interrupted
by close follows the same retirement owner.

The Windows plugin also checks that its registrar-owned messenger is available
before removing channel handlers during destruction. The selected Flutter engine
invalidates that messenger before destroying plugins. Hub ownership is detached
even when the engine's dispatcher has already taken over handler cleanup.

The [patch record](../../third_party/mpv_audio_kit/SHIZUKU_PATCH.md) owns exact
provenance, changed files, license preservation and the upstream replacement
condition. Lifecycle regression tests accompany the patch. No timeout starts a
second native free while the first native call is still running.

R2 does not enable the package's OS media session, network sources, decoder
effects or queue policy. Those capabilities require their own later-stage checks.

## Consequences

Explicit replacement pays the cost of joining the previous player and opening
another one. Automatic playback can reuse that player for a confirmed successor.
Overlapping playback still needs a shared mix and a single output clock. The local snapshot
adds a narrowly owned maintenance obligation until upstream provides equivalent
disposal. A native destroy already in progress remains awaited; it cannot be
abandoned or retried concurrently without risking a second free.

## Validation and replacement

Verify MP3, FLAC, WAV, M4A/AAC, Opus and Ogg with project-owned fixtures on the
selected Windows SDK. Exercise pause/resume, seek, natural completion, corrupt
and missing files, source recovery, repeated replacement and closing during a
load. Verify original bytes, shared UI state, keyboard return focus, scaled
layouts and actual Release startup/shutdown.

The [R2 acceptance record](../acceptance/r2-basic-playback.md) owns executed results. The application port permits
replacing this backend without changing the library schema or UI commands.
Restore a hosted dependency when upstream provides equivalent joined retirement
and passes the retained lifecycle and Windows checks.

## Playback progress presentation

Transport controls observe playback intent, phase, track, availability and
buffering. Progress and lyrics also observe the media clock, seeks and rate.
Volume controls observe level and retirement independently. Keep each display
on the narrowest matching signal. Session accounting and recovery can still
read the full snapshot. The animation signal carries no queue or volume state.

`material_ui` 1.14.0 supplies Slider input, focus, semantics and value indicators but has no
wavy track. Use its `SliderTrackShape` extension for the played segment, keeping the existing
Slider and its interaction ownership. The shared theme opts into the current 2024 appearance,
using the built-in handle and gapped volume track. The track height is 4dp and the handle height
is 20dp, configured through `thumbSize` for the compact playback bar. The handle retains the
component's 4dp width and 2dp pressed width.
The shape also supplies the lowered track rectangle so
thumb, overlay and pointer geometry use the same position.

The reference is Jetpack's [Slider track slot and thin-track example](https://github.com/androidx/androidx/blob/androidx-main/compose/material3/material3/samples/src/main/java/androidx/compose/material3/samples/SliderSamples.kt)
and [separate wave amplitude and phase](https://github.com/androidx/androidx/blob/androidx-main/compose/material3/material3/src/commonMain/kotlin/androidx/compose/material3/WavyProgressIndicator.kt).
The Dart track uses independently implemented sinusoidal cubic segments, bounded by visible width.
The widget owns and disposes its phase controller; pause, reduced motion, hidden ticker mode and
hidden application states freeze the displayed phase. Only the slider subtree animates.

The wave repaints at the animation cadence. Predicted thumb motion below one eighth of
a physical pixel can share a Slider value for up to 100 ms of track time to avoid
rebuilding accessibility information every frame. Whole seconds, drag input and
authoritative position resets update immediately.
