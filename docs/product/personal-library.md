# Personal library and listening state

The [regular player](interaction.md) owns the shell and transport. The [roadmap](../roadmap.md)
tracks delivery. These are the accepted interactions for the personal library.

## Session recovery

- On a normal launch, show the saved song and position paused. Wait for Play before starting
  playback. Keep the actual shuffled order, underlying order, repeat mode, priority entries
  and Previous history. Distinguish repeated occurrences of the same song. Restore the
  list that started the queue when its identity was saved. A legacy title alone cannot
  identify one of several lists with that name.
- After removing the current entry, retain its position and the next entry. Clearing the queue
  leaves an empty queue and a separately resumable song. Explicit queue edits survive exit.
- Keep an offline song dimmed in its original place. Preserve the time while it is missing.
  Reconnecting allows continuation. Next is available without waiting for reconnection.
- Opening a file from Explorer temporarily replaces playback, including repeated opens. Preserve
  the last regular session. Starting a new collection in the application establishes a new
  regular session. Launching without a file while already running only activates the window.
- Restore the window to a visible location, accounting for display changes. Keep existing
  volume, mute, appearance, sorting and calibration preferences.

## Home and history

Home pins the illustrated Continue listening card and both section headers above the
scrolling content. Open Now playing from the cover. Use the playback action to resume.
Recently played and Recently added each scroll through their full collection, side by side
when they fit or in separate tabs in a narrow window. Each section retains its scroll
position across tab switches. Selecting a song queues the full Recently played order,
starting at that song. Later history updates leave the queue intact.

When a song moves to the top of Recently played, move its artwork, title and actions
together and slide intervening rows down. Keep the current scroll position when
browsing older songs. Apply the same behavior in View all. With reduced motion,
show the updated order immediately.

Count actual listening time. Five seconds qualifies a song for Recently played. Reaching
half the duration or four minutes, whichever comes first, counts one play. A short track
played to completion also counts. Pauses, buffering, seeks and restored position contribute
no listening time. Count a play at most once per listening pass.

Original layout studies · [Wide Home](layouts/home.png) · [Narrow Home](layouts/home-narrow.png)

## Song lists

Use flat rows with a highlight for selection. Keep a fixed index before the square artwork.
The playing indicator replaces the number. Truncate long text without shifting the
second line or the trailing actions. In wide Library and Liked songs rows, reserve a
fixed column for the heart at the end of the song information. Keep about 48 dp
between the heart and the album icon. When the album link is hidden, keep the
heart before the duration.

When space permits, show a genre symbol and label together as one link. Open the
library group directly for one genre or Unknown genre. For multiple genres, offer
the distinct names in tag order. Dismissing the menu over a song must not play it.
Opening a genre keeps the queue intact. Back restores the originating list and
scroll position. During selection both album and genre links select the row.
Clicking a song outside its actions plays it.

Clicking the artwork flips it to the selection checkmark. Hover adds no extra circle.
Keep normal row playback. Support Ctrl toggling, Shift ranges, Ctrl+A and Escape. In
Library details, keep the tabs and replace only the path and playback actions with the
selection toolbar. Keep the list in place. In single-row headers, replace the header.
Offer favorite, add to playlist, play next, append and edit.
Preserve visible ordering across multi-song actions regardless of selection order.

[Original selection study](layouts/selection.png)

## Favorites and playlists

- Folders, playlist membership and favorites contribute to one library. Retain a song until
  its last source disappears. Keep missing or disconnected sources until explicitly removed.
  Removing a collection never deletes audio files.
- Favorites uses two expanding panels. Pick the heart for liked songs or the
  fan of covers for saved albums. The active panel owns playback and its menu.
  Give the localized title and count priority when the queue narrows the panels.
  Move the artwork below the title as needed and size the count independently.
  Move the arrow and artwork together on hover or focus. The arrow expands into the
  primary button with the panel. Switching panels alone never starts playback.
  In the saved album grid, reserve space for the heart beside the album name and
  artist. On short windows, fit the square cover above both lines of text.
  Saving an album leaves individual hearts unchanged. Liked songs form an
  exportable special playlist.
- Collection headers use a filled Play all button and a tonal Shuffle icon, followed by
  the actions available for that collection. Compact headers keep both button fills
  and show only the icons. Starting a queue from a row, Play all or Shuffle gives that
  list Pause and Resume, even after reordering, appending songs or changing the sort.
  Other lists keep Play all, including lists that contain the current song. After the
  final track ends, Replay starts at the beginning of the edited queue. During opening,
  prevent duplicate starts. Keep the action stable between tracks and disable Play all
  when no entry can play.
- Home and Favorites open the same record and track layout as Library.
  Record turns follow the collection that opened the album. Use the saved song
  order for the liked list and the disc and track order inside a personal album.
- Playlists uses cassette covers. Its detail header collapses as songs scroll,
  keeping the title and playback actions available. Drag to reorder tracks. When adding one song,
  mark playlists that already contain the file and disable those choices. This includes
  hard links when the filesystem identifies the same file. Independent copies can share a title.
- Add the entire queue in displayed order from its header or one song from its menu.
  Keep the first occurrence of each file. On confirmation, include external songs in
  the library without importing their parent folders. Cancelling leaves the library intact.
- Import M3U and M3U8 into independent playlists, including local songs outside registered
  folders. Keep unavailable local paths in their original slots. Skip nonlocal entries,
  report duplicates and skipped entries, and allow cancellation during import. Switching pages
  keeps the progress and Stop action available. Wait for the job to finish or stop before
  starting another import.
  Export M3U8 by default and support relative paths.
- Creation and editing share a dialog. Require a name and allow an optional description.
  Use a printed cassette without artwork, the first available cover until four distinct
  covers exist, then a four-image mosaic. A custom cover stays fixed until reset.
  Click artwork for local selection. The separate album action opens the current playlist's
  artwork with a switch to all albums. Empty playlists open all albums directly.
  Back preserves the draft. Only Save or Create commits changes.

Original layout studies · [Playlist](layouts/playlist.png) · [Collapsed header](layouts/playlist-collapsed.png) ·
[Playlist editor](layouts/playlist-editor.png)

## Tag editing

Enter from song information for a single track or from the menu of a multi-selection.
Enable editing for [supported writable MP3 and FLAC files](../architecture/0003-local-library-storage.md#tag-editing).
File properties remain read-only. Save revalidates the target, preserves audio and unrelated
tags, then refreshes the library and player. Cancel discards unsaved changes.

- Single song. Keep the title full width. Pair artist with album artist and album with year.
  Group genre, track and disc below. Center the album action under artwork and put Save as
  and Remove on the next line. The lyrics tab edits, imports or clears embedded lyrics.
- Batch. Keep mixed values until explicitly replaced. Clearing requires a distinct action.
  Allow per-field undo and cover reset. Exclude title and lyrics. Preview each affected
  song's changed fields and before/after values. Identify unchanged and unavailable rows.
  Stop finishes the current file. Retrying preserves numbering and skips completed files.
- Numbering. Enable explicitly and default to 1. Number selected songs consecutively in
  playlist order. Allow a different starting value and preview before saving. Write only the
  track tag. Reordering later does not retag or rename files.

[Single song](layouts/song-editor.png) · [Batch](layouts/batch-editor.png) ·
[Numbering](layouts/batch-numbering.png) · [Preview](layouts/batch-preview.png)

The layout references use sample data. Follow the grouping, alignment and action hierarchy
with the shared theme and Material components. Adapt to width and text scaling.
