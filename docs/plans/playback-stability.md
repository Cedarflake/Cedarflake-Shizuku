# Playback stability during the R9 feature freeze

Keep the [Alpha 4 behavior](../roadmap.md#execution-state) while reducing the
number of places that decide which occurrence plays, which commands still apply
and which views need an update. Use tag `v0.1.0-alpha.4` for comparisons.

## Boundaries

Reuse the [session and backend](../architecture/0004-basic-playback.md),
[existing catalog](../architecture/0003-local-library-storage.md), recovery
writer and production assembly. Keep the SDK, dependencies, engine, platform
thread policy, public controls, visuals, playback defaults and persisted formats.
Use generated fixtures and isolated profiles. Leave personal files, running
players, real output settings and system volume alone.

The session currently commits the same cursor changes in selection and confirmed
handoff. The playback loop coordinates pending work across several awaits.
Starting a library selection and appending it take different routes through the
catalog. Address each boundary independently. Keep one owner for each mutable
state and one serialized writer to the backend.

## Order and acceptance

1. **P0 — Establish the baseline.** Run the existing queue, handoff, recovery
   and dependency checks. Exercise combinations missing from those suites on
   the unchanged sources. Record any baseline failure separately. A test for a
   defect must fail for the expected reason before its fix.
2. **P1 — Queue and transitions.** Share occurrence activation across normal
   selection and acknowledged handoff. Keep preparation separate from commit.
   Verify duplicate files, play-next priority, shuffle, previous, pending mix
   edits, a detached current song, terminal events and paused restoration.
   Compare the visible queue, cursor, history and next occurrence after each
   operation, including cancellation.
3. **P2 — Asynchronous work and retirement.** Isolate transition decisions
   from backend effects. Retain generation checks and the order of open, seek,
   transport and disposal. Force delayed and rejected operations, newer intent,
   output loss, repeated closure and recovery. Check listeners, pending work
   and native lifetimes retire exactly once on the successful path.
4. **P3 — Update frequency.** Trace the playback clock, wave, controls and
   queue subscriptions. Compare rebuilds under identical ticks. Narrow only
   proven redundant work. Check pause, seek, buffering, track replacement,
   metadata, keyboard and accessibility updates still reach the right views.
5. **P4 — Cross-feature boundaries.** Keep selection and catalog resolution
   together in the library-to-playback binding. Check stale selections, moving
   and unavailable files, order, duplicates, limits and temporary playback.
   Run the [architecture checks](../development/verification.md#architecture-checks)
   and record durable ownership rules in the existing decisions.
6. **P5 — Integrated stability.** Exercise real decoding and the desktop shell
   with timed null output. Cycle queue edits, seeks, rate, native and mixed
   handoffs, library activity and shutdown. Reopen the isolated state paused.
   Sample memory, handles and progress after warmup and across repeated cycles.
   Follow the [extended qualification](r9-reliability-and-release.md#qualification-sequence)
   and keep hardware, listening and platform evidence separate.

## Change gate

Keep the [comparison procedure and measurements](../acceptance/playback-stability.md)
with the other acceptance evidence.

For each step run the affected checks serially, compare against the same inputs
and stop on an unexplained difference. Preserve failing test cases for confirmed
defects and fix them separately from structural changes. Keep each change
independently reviewable and reversible. Do not weaken existing assertions,
silence errors or change a fixture to mask a regression.

Review the combined diff, analyzer, behavioral and integration results before
delivery. An unexplained behavior change, stale command, lost durable data,
unresponsive action, crash or growing resource count blocks acceptance.
Keep outstanding [R9 qualification](r9-reliability-and-release.md#exit) open.
