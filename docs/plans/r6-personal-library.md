# R6 implementation plan

## Reuse and gaps

[Capability registry](../development/dependency-candidates.md) and
[application boundaries](../architecture/0001-flutter-application-boundaries.md) apply.
The [product contract](../product/personal-library.md) owns the behavior.
The [roadmap](../roadmap.md) owns stage status.

- Keep SQLite 3.9.2 binding, the catalog worker, transactions and stable song tokens.
  The current catalog only owns folder-backed tracks. Personal memberships need independent
  lifetimes. A catalog refresh must not discard saved queue order or collection membership.
- Reuse PlaybackSession, PlaybackController and the admitted mpv_audio_kit 0.8.1 adapter.
  Its paused open and exact seek support deferred continuation. Today queue state is volatile
  and Explorer opens replace it. Persist the queue separately from frequent position changes.
- Keep window_manager 0.7.0 and nativeapi 0.6.3 preferences. Inspect existing Windows callbacks
  and monitor bounds before adding geometry restore. Keep volume and mute ownership intact.
- Reuse material_ui 1.12.0, Material Symbols, existing artwork, list, motion and dialog owners.
  Before each new pattern, verify the official example and installed components against the
  accepted layouts. Inspect the actual affected page before applying a pattern elsewhere.
- Evaluate local path and encoding support for playlist exchange before choosing a codec.
  Inspect the patched audio_metadata_reader 1.8.1 writers before admitting another tag library.
  Qualify each container independently with disposable files. Keep unqualified writes disabled.

## Implementation order

1. **Listening session.** Add a playback checkpoint port, SQLite worker commands and a startup
   and shutdown binding. Preserve occurrence IDs, detached current song, transport modes and
   progress. Serialize writes, coalesce progress and reject stale startup reads. Exercise
   cold start, immediate close, interrupted writes, external activation and unavailable media.
2. **Window and history.** Restore usable bounds through the window adapter. Track listening
   time independently of media position. Persist recent activity and play counts by identity.
   Exercise monitor changes, pause, seek, natural completion, repeat and interrupted sessions.
3. **Library ownership.** Migrate retained sources and memberships in one transaction. Verify
   existing identities, moved and missing songs, multiple references and last-source cleanup.
   Implement collection queries, ordering, favorites and playlist exchange.
4. **Browsing and personal collections.** Integrate flat selection, Home, Favorites and Playlists
   through navigation, library selection and queue operations. Check keyboard return, duplicate
   handling, long labels, switching pages, cover selection and scrolling in wide and narrow windows.
5. **Tag editing.** Integrate single and batch drafts, per-song previews and explicit writes.
   Recheck identity at commit, coordinate with synchronization, verify audio and other tags
   remain intact, refresh successful entries and preserve failed edits for retry.
6. **Integrated review.** Reopen a library across normal exit and interruption. Exercise the
   full selection, collection, restoration and editing paths with unavailable media and a large
   queue. Check responsiveness, focus, reduced motion, scaling, retries and resource shutdown.

## Exit

Advance only after every [R6 exit condition](../roadmap.md#delivery-sequence) and the
[stage review](../development/verification.md#stage-exit-review) pass. Keep system media
controls in R7 and playback speed in R8. No artist favorites, automatic renaming or source
file deletion.
