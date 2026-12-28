# R9 — Reliability and release

Use the [Windows x64 runner](../architecture/0002-windows-foundation.md), the
[SQLite catalog](../architecture/0003-local-library-storage.md) and the
[existing playback backend](../architecture/0004-basic-playback.md). The production
session already owns queue restoration and joined shutdown. The short integration
workflows do not cover extended playback, large migrations or an installed Windows
identity. The [alpha workflow](../development/verification.md#alpha-releases)
prepares a Windows MSI, portable ZIP and an unsigned MSIX test package alongside
the Ubuntu DEB and Apple silicon DMG. Signing, Store registration and publication are
separate decisions.

## Windows accessibility qualification

Treat Windows accessibility as a separate reliability check for the player. Keep
[the native bridge and incremental checks](../development/verification.md#windows-accessibility)
active on the pinned SDK and during upgrades. A screen can paint correctly while
Windows still has an outdated child list.

1. With playback active in a large catalog, alternate Songs and Folders. Hover
   both source controls, dismiss with Escape, descend into mixed and nested
   folders, and return through the path. Include unavailable sources and long paths.
2. Repeat with the queue open. Move through sort, search, track menus, settings
   dialogs and compact playback controls. Check the names and actions that Windows
   exposes, including newly opened items and the removal of dismissed ones.
3. On an interactive desktop, repeat with a screen reader running before launch and
   with one connected during playback. Verify spoken labels, keyboard focus and
   activation across normal, fullscreen and mini views. Close and reopen paused.
   A missing action, orphaned update, unresponsive control or process exit blocks
   qualification. Record the SDK, Windows version and last successful interaction
   without collecting private media or screen-reader output.

## Windows update qualification

1. Stage one allowlisted x64 payload. Bind the tag, numeric build, source commit,
   architecture and Quality run to each distribution. Recompute the package digests
   before publication. Release notes and an existing tag never replace binaries.
2. Use WiX 7 for Windows Installer, the Windows SDK for a test-only MSIX and
   Velopack for portable updates. Keep the desktop executable and the entire
   catalog separate. Only an installed product or a verified portable layout
   can enter the corresponding updater. A packaged process never uses either.
3. In Settings, offer a manual check and an opt-out for automatic checks.
   Only check after startup, prompt on an available release, and require separate
   user decisions to download and restart. The updates feature owns discovery,
   progress, verification and handoff. Bootstrap owns normal retirement.
4. Verify the original Alpha 1 ZIP migration with a private test catalog. Use
   explicitly labeled fixtures for installed and packaged upgrade paths that
   had no public predecessor. Exercise fresh install, upgrade, downgrade refusal
   and uninstall in an isolated guest. Check retries, wrong versions, corrupt
   downloads, an interrupted handoff, restoration and the package identity.
5. Require the previous or new runnable version after failed replacement,
   intact music, settings and a restored paused queue. Track package verification
   separately from device qualification. A test MSIX is not a Store upgrade path.

## Qualification sequence

The [playback stability plan](playback-stability.md) covers the first pass with
the [current feature freeze](../roadmap.md#execution-state).

1. **Playback and recovery.** Start with generated audio, timed null output and an
   isolated catalog. Exercise native handoffs and crossfades separately. Combine
   skips, changes in speed and pitch correction, paused seeks and repeats. Check
   the clock advances on the intended occurrence. Compare live backends, handles
   and memory after warmup and repeated shutdown. Reopen paused with the same
   order, history, current occurrence and position. Follow with a multi-hour
   Profile or Release run covering library activity during playback.
2. **Library scale.** Migrate an isolated catalog from the supported previous schema.
   Validate track identities, playlists, favorites and queue order through the
   queue limit. Check integrity after interrupted work and a retry. Separately
   import a generated folder tree and measure search and input latency during
   indexing, scrolling and cancellation. Compare the same workload before and
   after fixes. Keep synthetic catalog checks separate from file scanning.
3. **Windows and devices.** Complete the outstanding [Windows controls](r7-windows-player.md)
   and [audio](r8-advanced-audio.md) checks on real hardware. Exercise display
   scaling, monitor changes and window restoration across the three player forms.
   Verify listening quality separately from clock and sample measurements.
4. **Distribution.** Evaluate established Windows packaging against installation,
   identity, upgrade, data retention and uninstall requirements. Check a versioned
   build with its native dependencies, notices and diagnostics on clean Windows 10
   and 11 x64 systems without development tools. On both fresh install and upgrade,
   verify the name and icon in Windows media controls during playback and after
   paused restoration. Check existing catalogs and settings survive upgrade and
   original media remains intact through uninstall.

## Linux and macOS desktop work

Use the [Flutter desktop templates](https://docs.flutter.dev/platform-integration/desktop)
from the pinned SDK. The existing window manager, file picker, SQLite and mpv build hooks
have desktop implementations. Restore the Linux and shared Darwin plugins from the
same mpv snapshot for system media commands. Verify the native audio libraries, PCM input pipes, window channels and host
file identity rules on each system.

1. Add Linux x64 and macOS Apple silicon hosts and native build checks. Keep the
   Windows runner and its existing catalog location. Use the same application
   bootstrap, playback session, library, artwork, lyric and wave owners on all three.
2. Validate native file paths, identity, playlists, local activation and safe tag
   operations. Exercise distinct case-sensitive names, nested folders, links,
   unavailable files, favorite persistence and reopen on an isolated catalog.
3. Bind platform output routing and media commands. Check the native decoder,
   BPM analysis and live waveform, automatic and mixed playback, pause, seek and
   joined shutdown on each host. Exercise the actual runner and restored session.
4. Build platform-specific candidates from clean outputs with the required notices.
   Check each on its target OS before declaring support. Qualify desktop integration,
   distribution formats and signing separately from compilation and silent tests.

## Exit

Apply the [stage review](../development/verification.md#stage-exit-review) to the
[roadmap requirements](../roadmap.md#delivery-sequence). Keep unresolved device,
listening and installation checks open. Distribution testing uses isolated installs.
Publishing a release requires separate authorization.
