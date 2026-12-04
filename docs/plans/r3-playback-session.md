# R3: Playback session

Status: active implementation plan

## Outcome and scope

Deliver one application-owned playback session: the complete current library list becomes
an editable queue starting at the selected song; previous/next, shuffle, repeat, play-next,
append, reorder, remove and clear share this owner. Removing the current entry or clearing
keeps current audio playing. Unplayable files are skipped with visible feedback; an exhausted
failure traversal stops. External-file activation replaces the queue with that file.

R6 owns playback-session restoration and R8 owns gapless playback and crossfade. Preserve existing navigation,
slider/volume behavior and engine retirement. Do not redesign the library or navigation rail.

## Dependencies and boundaries

- Retain the admitted mpv adapter and its single-source lifetime. `PlaybackController` owns
  backend commands and joins retirement; a separate session owns queue policy and completion.
- Pure queue values use stable entry identities independent of catalog IDs, allowing duplicates.
  Queue order is also the displayed playback order. Shuffle retains the current entry and uses
  a permutation without repetition; previous follows the actual visited entries.
- Read the full catalog through the existing worker, independently of the 100-row browser page.
  Bound admission to 100,000 entries; reject larger inputs explicitly without truncating them.
  Reject late collection results after a newer user selection or external-file request.
- Use `material_ui` 1.12.0 `IconButton`, `MenuAnchor`, `MenuItemButton`, `ListTile`,
  `ReorderableListView.builder` and `SnackBar`. Keep built-in input/focus/semantics.
  Installed examples and official [reorderable list](https://api.flutter.dev/flutter/material/ReorderableListView-class.html)
  and [menu anchor](https://api.flutter.dev/flutter/material/MenuAnchor-class.html) APIs establish
  the composition. Use `onReorderItem` final indices; preserve keyboard reorder actions.
  The M3 website examples could not be extracted; installed package examples were inspected.

## Sequence and owners

1. Define session values/rules and the application owner; simplify engine command execution only
   where needed for clear request authority. Guard completion and errors against reentrant callbacks.
2. Connect library selection, row actions and external activation through the session at composition.
3. Add previous/next and mode controls to the centered transport group; implement the supporting
   queue panel using existing Material components. Preserve browsing state and panel return focus.
4. Apply the accepted feedback sketch: one coalesced SnackBar above the bar, failure status and
   retry per queue row, no aggregate queue banner or error row inside the playback bar. Use short
   labels; only output/backend startup failures use error color, others use onSurfaceVariant.
5. Verify the affected workflow, review ownership and update acceptance and roadmap status.

## Queue motion and transport presentation follow-up

1. Reuse the installed `material_ui` 1.12.0 Expressive IconButton variants and native state
   feedback. Apply the opt-in to the transport group; retain the central filled action and
   use tonal previous/next buttons and standard shuffle/repeat toggles without changing session behavior.
2. Animate the supporting layout with the library's `Springs.expressiveDefaultSpatial` and
   `Springs.expressiveDefaultEffects`. Keep the panel mounted through exit, continue from
   current position/velocity on reversal, and retire hidden-page transitions before reparenting.
3. Check rapid reversal, resize, reduced motion, focus return and queue continuity between
   browsing and Now playing. Reuse workspace tests and inspect the current application via
   hot reload; do not create another client or close the user's window.

## Acceptance and exit

- Completion advances once; manual next/previous, shuffle and all repeat modes follow their rules.
- Queue edits preserve entry identity and the agreed current-audio behavior, including duplicates.
- Play-next remains next under shuffle. Reordering and removing upcoming songs changes actual order.
- Failures skip within a finite traversal; exhausted queues stop and can be retried after recovery.
- Rapid selection, delayed collection reads, stale engine events and shutdown cannot revive old work.
- Actual UI supports queue entry/actions, keyboard reorder, Escape and return focus; narrow windows,
  200% text scaling and reduced motion keep transport reachable without redesigning the player.
- Existing controller/lifecycle checks remain valid. Add only meaningful session regression coverage
  and real integrated queue workflow evidence with muted synthetic fixtures.
- Use the selected SDK serially. Preserve the user's running window; use an isolated source/profile
  for native checks when the development executable is already in use.

The stage remains open until integrated behavior and resource retirement pass the
[stage review](../development/verification.md#stage-exit-review).
