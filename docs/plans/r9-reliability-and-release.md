# R9 — Reliability and release

Use the [Windows x64 runner](../architecture/0002-windows-foundation.md), the
[SQLite catalog](../architecture/0003-local-library-storage.md) and the
[existing playback backend](../architecture/0004-basic-playback.md). The production
session already owns queue restoration and joined shutdown. The short integration
workflows do not cover extended playback, large migrations or an installed Windows
identity. The [packaging candidates](../development/dependency-candidates.md) still
need evaluation before selecting a distribution format.

## Qualification sequence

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

## Exit

Apply the [stage review](../development/verification.md#stage-exit-review) to the
[roadmap requirements](../roadmap.md#delivery-sequence). Keep unresolved device,
listening and installation checks open. Distribution testing uses isolated installs.
Publishing a release requires separate authorization.
