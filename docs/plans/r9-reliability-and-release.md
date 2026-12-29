# R9 — Reliability and release

Use the [roadmap](../roadmap.md#r9-priorities) for priorities and the
[qualification record](../acceptance/r9-reliability-and-release.md) for existing
coverage. Keep the [feature freeze](../roadmap.md#execution-state) in effect.
Use generated files and isolated profiles. Preserve personal media, running
players, system volume and output preferences.

## Qualification sequence

### Library activity during playback

1. Import a generated tree through the normal folder picker. Include nested
   folders, duplicate names, artwork and files with unreadable metadata.
   Record the fixture size, storage type, build mode and window configuration.
2. With a track playing, compare the same search, scroll and queue actions
   before and during indexing. Measure input to visible response, long frames,
   cancellation to idle and playback interruptions in Profile or Release.
   Compare the same files in a wide directory and in small subdirectories.
   Measure discovery, media inspection and final catalog refresh separately.
3. Cancel an import, resume it and repeat with an interrupted process. Reopen
   the catalog and check the remaining work, stable identities, favorites,
   playlists, queue order and position. Check database integrity, foreign keys
   and unchanged source hashes. Compare with an uninterrupted import.
4. For changes to schema or persistence, run the affected migration and
   [queue limit checks](../acceptance/playback-stability.md#selection-and-command-order)
   separately. Generated database rows bypass file enumeration and decoding.

### Playback and recovery

Reuse the [playback checks](../acceptance/playback-stability.md) for the affected
boundary. Compare against the same inputs and record any unexplained difference.
Keep the [session](../architecture/0004-basic-playback.md) responsible for the
queue and the [catalog](../architecture/0003-local-library-storage.md) responsible
for persistence. Check stale notifications, rejected writes, interrupted
handoffs and shutdown. Repeat the [extended run](../acceptance/playback-stability.md#extended-run)
when playback lifetime or sustained resource use changes.

### Windows hardware and display

Use the [Windows controls](r7-windows-player.md) and [audio](r8-advanced-audio.md)
checks together. Include the physical keyboard and headset, built-in speakers,
USB and Bluetooth where available. Record which combinations were exercised.
Compare direct handoffs at a fixed sample rate with transitions between
44.1 and 48 kHz, both during a scan and at idle. Record audible continuity
separately from [playback clock timing](../acceptance/r9-reliability-and-release.md#decoder-and-playback-clock).
Move the normal, mini and fullscreen player between displays at different
scales. Reopen paused and check bounds, focus and access to controls.

## Windows accessibility qualification

Keep the [native bridge checks](../development/verification.md#windows-accessibility)
on the pinned SDK and during upgrades. On an interactive desktop, test both
a screen reader running before launch and one attached during playback.

1. Alternate Songs and Folders during playback in a large catalog. Hover both
   source controls, dismiss with Escape and navigate into mixed and nested
   folders and back. Include unavailable sources and long paths.
2. Open the queue. Check sort, search, track menus, settings dialogs and compact
   playback controls. Verify that Windows exposes new actions and removes
   dismissed ones.
3. Verify spoken labels, focus and activation across normal, fullscreen and
   mini views. Close and reopen paused. A missing action, orphaned update,
   unresponsive control or process exit blocks qualification. Record the SDK,
   Windows version and last successful interaction without collecting private
   media or screen-reader output.

## Windows update qualification

Use the [Windows upgrade procedures](../development/verification.md#windows-upgrade-checks)
and [distribution rules](../architecture/0007-windows-updates.md). Reuse the
[previous sandbox results](../acceptance/r9-reliability-and-release.md#windows-upgrades)
for unchanged paths.

1. On clean Windows 10 and 11 x64 guests without developer tools, check the
   candidate and its runtime dependencies, notices and diagnostics. Test fresh
   install and upgrade. For each, verify the Shizuku name and icon in the
   system media panel during playback and again after restoring a paused session.
2. Exercise the installed and portable update routes with isolated data. Check
   startup discovery, opt-out, manual checks, explicit download and restart,
   cancellation, integrity rejection, retry and an interrupted handoff. Verify
   the running version, restored session and settings after success or rollback.
3. Check downgrade refusal and uninstall where applicable. Retain user data
   and original media. Test the unsigned MSIX separately on Windows 11 with
   package deployment. Keep it out of the in-app updater.

## Linux and macOS desktop work

Build on the [hosted desktop checks](../development/verification.md#linux-and-macos)
with the Ubuntu 24.04 x64 DEB and Apple silicon DMG on their target desktops.

1. Install the package and open local files through the desktop. Verify access
   after relaunch, including macOS bookmarks. Exercise nested directories,
   case-sensitive names where supported, links, offline files, playlists,
   favorites and authorized tag edits on disposable copies.
2. Exercise system media commands, real audio routing, native and mixed
   transitions, tempo analysis, the live wave, pause, seek and joined shutdown.
   Reopen the same session paused. Check file identity and queue state.
3. Verify upgrade and removal, retained user data, notices and diagnostics.
   Record platform-specific limits separately from the hosted builds.

## Exit

Review the [stage exits](../roadmap.md#delivery-sequence) with the
[stage review](../development/verification.md#stage-exit-review). Use the
[release workflow](../development/verification.md#alpha-and-beta-releases) to verify
the source revision, tag, numeric build, architecture, Quality run and digests.
The MSI, ZIP and test MSIX must trace to the same Windows payload. Signing,
Store registration and publication remain separate decisions.
