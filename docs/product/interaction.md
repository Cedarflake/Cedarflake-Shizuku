# Application layout and interaction

Status: accepted regular-player interaction baseline

This document owns layout and interaction decisions. The [product overview](overview.md) owns
functional scope; the [roadmap](../roadmap.md) owns implementation order. The accepted sketch guides
composition, grouping and proportions. Implement those decisions with the admitted Material
components and verify the actual window against the reference at each affected delivery.

## Application shell

- Use Flutter Material 3 components, shared color/type/shape roles and Material Symbols Rounded.
  Icons use a thin rounded appearance, with filled selected states where the symbol supports them.
  Use the paired 15-second icons derived from Material Symbols Rounded in all transport layouts.
- With navigation collapsed, align the 28dp primary-colored Shizuku mark and name with
  the content surface. Hide the pair when the full search field no longer fits.
  With navigation expanded, center the Shizuku mark on the same vertical axis as the
  import and navigation icons. Leave 8dp between the name and the 48dp collapse button.
  Size the rail to the widest of the header row, import button and navigation items,
  allowing 40dp total for horizontal margins.
  Inline search aligns with the content surface. Modal navigation leaves the underlying
  content in place.
  Preserve the query and input focus across width changes. Windows uses the full-color icon.
  Center the brand, 44dp search bar, rail menu and window controls on the same axis in the
  64dp application bar. Leave 10dp above and below search and preserve a draggable gap.
  Align the folder-import action with the library tabs.
  Preserve Windows drag, resize, maximize/restore, system menu and window controls. Interactive
  controls remain above the bar's drag background. Now playing uses its own title without a brand.
- Primary destinations are Home, Library, Favorites and Playlists. Settings remains
  an icon-only button with a tooltip at the bottom of the navigation rail. Library groups
  songs by album, artist, genre and folder. The Folders tab owns source management,
  scanning and recovery.
  Rescan and Remove live in the trailing overflow menu
  with Material icons, without a separate action row. Scan progress, Stop and the terminal
  result use the shared application notification position, independent of the active tab.
  Remove unregisters the folder. Keep songs with another library source and preserve files on disk.
  The File Explorer action opens a source or subfolder directly. On a song or queue row
  it selects the audio file in its containing directory.
  Import remains the rail action.
  Use a single Library header row with Songs, Albums, Artists, Genres and Folders on the left and
  the active count and sort menu on the right. Artist, genre and folder details add a
  navigation and playback row. On an album, the record carries Play all and Shuffle
  and the track list has its own Back and collection actions.
  Song rows follow the
  [personal library layouts](personal-library.md#song-lists). The complete ordered song list is available
  before scrolling. Build rows and load artwork on demand. During a scan, keep the previous
  list usable and refresh it when the scan completes, stops or fails.
- The rail has a menu control and a prominent folder-import action below it, followed by a 24dp
  gap before primary destinations. The collapsed rail displays labels below icons.
  At large text sizes, keep the icons, tooltips and accessible names. Expanded
  navigation fits the indicator to its icon and label. Each destination keeps its own
  color and shape as its highlight enters or leaves, including during rapid switches.
  The menu moves beside the brand while the import icon stays anchored. The import button
  expands to fit its icon and label. At constrained widths, expanded navigation overlays
  content with a scrim, closes on selection or Escape and restores focus.
- Settings has a category column beside the scrolling controls. In narrow windows
  move the categories into a single row above the controls. Keep the selected category
  while resizing, returning from a subpage or changing the interface language.
  Choose System, Light or Dark using the three preview buttons. The selected
  brightness and color take effect immediately and persist across restarts.
  A rejected save keeps the current appearance and offers Retry in a snackbar.
  Language follows the system by default. Use Simplified Chinese, English or Japanese for
  matching system languages and English if none match. The menu lists each language by
  its own name. A manual choice takes effect immediately, persists across restarts and
  overrides later system language changes until Follow system is selected again.
  The player and tray use the same language. Song tags, lyrics, paths and user-created
  names keep their original text. Theme and language changes preserve the current
  browser page and playback session.
  Playback and effects pairs the equalizer preview with the crossfade switch and
  groups the duration, pitch and loudness settings below. Appearance and lyrics
  includes brightness, accent, artwork color, lyric style, font, language and
  reduced motion. Output and sync pairs the active device with wave calibration.
  Window and shortcuts also holds version, updates and the full-window license
  page. Omit categories and actions that are unavailable on this platform.
  Equalizer and Global shortcuts open inside the Settings content area. Their
  back buttons and titles start at the leading edge of the content area and scroll
  with the centered settings controls.
  Keep window controls available and restore the focused row and scroll position on return.
- Output and sync shows the active device once alongside its saved wave correction.
  If the preferred device disconnects, distinguish it from the active system fallback.
  At startup or when the active output changes to a Bluetooth headset without a saved
  correction, show a brief reminder above the playback bar with a direct action to
  open the same manual calibration dialog. Offer it once per activation of that
  output, including before playback starts. A saved zero counts as calibrated.
  Preview a repeating beat and adjust the wave delay from 0 to 500 ms. The side buttons
  step by 5 ms. Reset sets the draft to zero. Follow beat accepts clicks or Space and
  hides the wave while collecting eight taps. A consistent result returns to fine tuning
  for audible comparison. Only Save persists the draft. Cancel and Escape discard it.
  A change of output closes calibration. Switching back recalls that output's saved value.
  When muted, offer sound for the calibration preview inside the dialog. Only the
  calibration beat uses the last nonzero volume. The player remains muted throughout.
  Preview temporarily pauses the current song. Leaving resumes it only if playback has
  not been superseded. The correction affects wave motion alone, leaving the seek handle,
  lyrics, track audio and queue on the original clock.
- Lilac is the default accent. Rose, sea and amber have their own light and dark
  palettes. The system accent follows the host color independently of brightness.
  Printed illustrations use a contrasting ink on a colored surface in both modes.
  Honor system motion preferences even when the app's reduced motion setting is off.
  Use `surfaceDim` for navigation and outer chrome and `surfaceBright` for browsing and supporting
  content. In light mode the search field and browsing playback bar use `surfaceContainerLowest`
  to stand out from the window. In dark mode they use `surfaceContainerHigh` and
  `surfaceContainer` respectively. Keep the bar color through the start of the Now playing
  transition. Menus use `surfaceContainer` and settings cards use `surfaceContainerLow`.
  System color updates retain the active page and playback session.
  The import FAB is flat at rest and uses a small hover elevation; component state layers and
  keyboard focus cues remain active.
- Pointer clicks retain logical focus for return paths without keeping a keyboard focus highlight.
  Keyboard input restores visible focus cues; hovering does not change the input mode.
  On Library tabs and the record's playback, paging and favorite controls, only the
  painted shape responds to the pointer. Gaps and transparent corners are inert.
  Keep tab hover and keyboard feedback inside the animated outline.
- Vertical browsing, queue and settings views share the lyric view's short mouse-wheel easing.
  Repeated wheel input preserves its distance; reversing or pressing a control interrupts the
  previous motion. Retain native touchpad input, scrollbar dragging and queue reordering.
  Reduced motion uses immediate wheel movement. Reserve space for vertical scrollbars at the
  trailing edge of lists so the thumb and track stay clear of rows and their controls.
- Search belongs to the browsing header. The rail import action invokes source registration.
- The bottom playback bar persists across browsing and the full now-playing presentation. The
  application session owns playback independently of navigation and widget lifetime.
- Keep the current [playback speed](#playback-preferences) visible on the regular bar.
- Browsing content sits in a rounded surface beside the rail. The rounded playback bar shares
  that content column, leaving navigation full-height. The first row contains track identity,
  transport and volume controls. Keep the transport group centered at all supported widths,
  with track information and volume in equally sized flexible regions on either side.
  Place shuffle, back 15 seconds, previous, play/pause, next, forward 15 seconds and repeat
  in that order. The right side holds speed, EQ, volume and queue. Collapse the volume
  slider first. When space is tighter, move shuffle, repeat and EQ into More between
  speed and volume. Keep the central transport centered.
  The track entry, including its hover and hit area, fits the artwork
  and text up to its available width; long text truncates without displacing transport controls.
  When a track is present, place an independent Like button immediately after the title and
  artist block, vertically centered across both lines. Keep it visible as the text truncates.
  The button shares the song list's liked state and does not open or close Now playing.
  The second row places the seek slider across the available width,
  with elapsed time and duration at its ends. Hover to preview the time under the pointer.
  Drag to preview the thumb position and release to seek. Keep a single readout showing
  the target time and duration. The thumb moves directly to the confirmed position.
  The seek handle's bottom inset matches the first-row
  controls' top inset. The played segment uses a thin wave that moves only during playback,
  continuously mixing short impulses, elastic movement and sustained flow from the
  current audio. Rhythmic attacks, sustained sound and repeating patterns change the
  mixture within a song; no fixed genre preset is selected. Shape and amplitude ease
  between mixtures while clear accents briefly push and hold the wave. Repeated
  distorted kicks compress the wave vertically just before the hit and drive a
  short forward stroke on the attack. Each stroke settles back into the ordinary
  travel distance. Isolated percussion retains the live response. The entire
  visible wave keeps uniform spacing. Translation responds independently of wavelength;
  spacing changes are gradual and cannot make crests stall or reverse. Dense passages
  increase overall travel, and sustained passages reduce it; repeated accents do not
  accumulate slowdown.
  Timing is independent of track duration, window width, seek progress and output volume.
  Without signal measurements it uses two detected beats per cycle, bounded to
  500–1800 ms; without either input it uses 750 ms. Changes preserve displayed phase.
  Tempo follows local segments throughout playback, refreshing every two seconds from
  a centered 12-second window and filtering isolated estimates through a three-result median.
  Seeking re-evaluates the new position; pause and buffering suspend analysis. Tempo
  recognition has a short delay; signal measurements follow the audible position,
  responding promptly on accents and easing back between them. This does not synchronize
  wave crests to individual beats.
  Pausing freezes its current shape and phase, and resuming continues from that phase.
  Reduced motion also freezes the wave. The remaining segment and the volume control in the
  regular playback bar use thin straight tracks.
  On track replacement, retain the existing cover and theme while new artwork loads, then
  transition directly to the new image and colors. Keep a complete cover visible even when a new
  selection interrupts the transition. Track text cross-fades. Loading and buffering keep the
  height of the bar and the positions of the transport and seek controls unchanged.
  While opening a song or waiting for playback to recover, replace the wave and handle with
  one indeterminate indicator on the same track. Keep the regular player's time labels.
  Seeking within local audio goes straight to the new position, including with crossfade.
  The waiting track has no seek action, hover preview or keyboard adjustment. Discard interrupted drag previews
  and resume at the reported position. Use a stationary indicator for reduced motion.
  Confirmed missing artwork uses the generic cover and application scheme. Rapid selections
  cannot restore a superseded track's artwork or color.
  The progress handle advances smoothly between playback-clock updates. Pause and buffering stop
  prediction; dragging, seeking and track changes take priority immediately. Predictions are bounded
  when the clock stops updating, and reduced motion uses reported positions directly.
  Clicking the regular seek bar gives it focus for the next arrow key. The slider
  owns input, semantics and drag feedback. At narrow widths
  or increased text scale, the volume button opens a compact anchored panel above it with a volume
  icon, horizontal slider and numeric value. It has no modal scrim or confirmation action. Outside
  clicks and Escape dismiss it; keyboard dismissal restores focus to the volume button.
  The volume icon beside the slider toggles mute and restores the last nonzero volume. The compact
  panel's anchor button only opens or closes it. Noninteractive panel space uses the arrow cursor.

## Playback preferences

The speed button shows the multiplier, including x1 at normal speed. Its anchored
panel contains a speed icon, a slider from 0.5× to 2× in 0.1× steps and the current
value, all on one line. Select the value to return to x1. A change applies to all tracks and persists until changed.
The pitch menu in Playback and effects offers preserving the original pitch
(default) or letting it change with speed. Use media
time for seeks, progress, lyrics, wave timing and the Windows timeline.

Back and forward move 15 seconds from the current or pending seek position. Stop
at zero on rewind. Advancing to the end during playback follows the current queue
mode. While paused, stay at the end of this track. Play then restarts it from zero.

Use gapless playback by default. Crossfade is opt-in under Playback and effects,
with a 1–12 second range and a 5 second default. Use equal-power fades, keep
consecutive album tracks and single-track repeats gapless, and use a short
transition of about 300 ms for manual switches while playing. Never fade a
paused switch. Durations are elapsed listening time, including at non-default
rates. Limit each overlap to a quarter of the shorter track's playing time.

Keep the current song audible when changing this preference. If enabling crossfade
requires a different output path, show the pending change until a pause, a new
selection or an ordinary track boundary. Preserve gapless album and repeat transitions.
When mixing, apply the new setting to future transitions and finish any accepted handoff.

Change the displayed track, queue cursor, lyrics and Windows metadata at the
equal-gain point. Transition artwork and colors together and use the mixed audio
for the wave. Before that point, Next finishes the handoff without restarting
the incoming track. After it, Next selects the following entry. Pause freezes
both inputs. A seek or restart uses the displayed track and its own position.
A failed preparation leaves the outgoing track intact for normal queue recovery.

Follow the system output by default. If the chosen output disappears, continue
through the system default and return when the chosen device reconnects. Keep
volume and mute global. Recall wave compensation for the actual output.
A successful switch to another device is silent in the interface. If audio output fails
and no device is available during recovery, show a waiting notice and remove it on recovery
or pause. If playback stops, offer Retry at the retained position.
Loudness normalization defaults to off. Offer track, album and automatic modes.
Automatic uses album gain for consecutive album playback and track gain for
shuffle or playback across albums.

The EQ button opens a dialog. Share its enable switch, preset selector, ten
vertical sliders and reset with a subpage inside the Settings content area.
Keep navigation and transport visible. Back and Escape restore the previous
settings position. Use 24 dp tracks,
±6 dB around zero at 31, 63, 125, 250 and 500 Hz and 1, 2, 4, 8 and 16 kHz.
Drag in 0.5 dB steps with a gentle snap to zero. Fine-tune by 0.1 dB with
the wheel or arrow keys. Double-click to reset one control.
Advanced options in Settings can extend the bands to ±12 dB. Expand the
range automatically for larger saved gains without changing them.
EQ starts off. Start manual preamp at 0 dB with automatic preamp compensation
and clipping protection on. Show the compensation from the combined response
separately from the manual value. Share EQ globally unless per-output memory is enabled.

Offer flat, pop, rock, electronic, classical, jazz, vocal, bass and treble presets.
Manual edits update a recalled custom slot. Switching presets preserves that slot.
Settings manages named presets, including save as, rename and delete. Overwriting a
saved preset requires an explicit save. Built-ins cannot be overwritten.

## Launching and external files

Keep one player window per Windows user session. Launching Shizuku again activates the existing
window and restores it if minimized. An accepted local audio file replaces the queue with that
single file; the previous player retires before the new file starts. Repeated requests select the
last accepted audio file. Launching without an audio file preserves playback.

The external queue lasts for this run. [Session recovery](personal-library.md#session-recovery)
retains the listening position from before the first external request.
Opening an external file does not import its directory or modify the source. Liking an external
song adds only that file to the library and leaves the temporary queue intact. A file outside the
catalog uses its original filename when catalog metadata is unavailable. Missing or invalid files
use the existing playback error and retry flow. File associations are registered by installation;
development startup does not change Windows defaults.

## Windows controls

The tray icon remains present while the process runs. A click restores the active window.
Hovering shows playback status, title and artist. The menu opens Shizuku, controls transport
and exits directly. Closing the window or pressing Alt+F4 asks by default. The choice can be
remembered or changed under Settings → Window and shortcuts. Escape and outside clicks dismiss the prompt.
In mini the confirmation fills the window. Cancel sits beside the tray and exit actions.
Cancel and Escape return to the same frame without saving a new preference.
Hiding preserves playback. If the tray is unavailable, keep a visible choice to cancel or exit.

Windows owns selection among system media sessions. A paused restore publishes the current
track without starting playback. Media keys and the Windows panel share the player queue.
When a song is loaded, hovering over the Windows taskbar button shows its title,
artwork and controls for previous, play or pause, next and like or unlike. The heart
uses the same file identity and single-file import behavior as the playback bar.
Unavailable actions are disabled. Without a song, show the normal window preview.
Settings → Window and shortcuts → Global shortcuts keeps the rail and transport visible. Play/pause,
previous, next, volume up/down and window visibility start unassigned. Escape cancels
recording or returns to Settings when idle. Backspace
or Delete clears one binding. A conflict leaves the previous shortcut active.

## Listening forms and appearance

Now playing opens mini or fullscreen in the same window. Artwork, information and transport
move into place within the destination frame, respecting reduced motion. Mini keeps the
wave visible across the available width. Hovering over the track or dragging the thumb
shows elapsed or preview time and duration above the thumb. Hover or keyboard focus in
the information area replaces the centered title and artist with controls.
The cover tooltip includes the album when available.
Favorite, shuffle and repeat sit to the left of volume and share their state with the main player.
Put back and forward 15 seconds outside previous, play/pause and next in the lower row.
Align the seek buttons with the outer toolbar buttons and use a subtler circular fill
than previous and next.
The mini volume button expands the play button into an equally tall volume slider.
It toggles the controls without changing the volume. Dragging to zero mutes playback.
A second click or Escape returns to playback controls. Leaving the controls restores
track information after any drag ends. The next hover starts with playback controls.
Mini first opens near the upper-right corner of the current display's work area. Subsequent
visits restore its own position and size. Drag the free space across the top to move it.
Hovering over the cover shows track details. Only the toolbar heart toggles favorites.
The cover, pin, restore and playback controls do not drag the window. Pinning applies
only to mini. Returning restores the normal frame and the existing page.
Fullscreen hides toolbars after three idle seconds,
keeps progress available and places the queue at the right edge. Escape closes the queue
before leaving fullscreen. With no lyrics, center the cover and metadata.

Interface font and artwork-derived color are independent of the light/dark preference.
Regular and fullscreen listening share lyric font, size, weight, spacing and alignment.
The style dialog places the live preview beside the controls on wide windows and above them
on narrow windows. It mirrors the current lyrics from the player and shows a sample from
Settings. Both use the playback typography. Resetting lyric styles preserves other preferences.
Empty content regions show an indeterminate indicator after 250 ms. Keep existing content
during refresh and use measured progress when a task has a known total.

## Browsing and import

Folder selection cancellation leaves the library unchanged. Accepted imports immediately show an
operation state with progress, a working cancel action and accessible completion/failure feedback.
The library stays usable during scanning. When a resumed scan checks the folder again,
show the number of items checked in this pass and keep Stop available. Show completion
after the check finishes.

If a folder has unresolved file issues, the scan
result offers View. Place an amber warning button immediately before the folder's overflow
button while issues or confirmed missing songs need attention. Its menu offers issue details,
Retry all and the applicable cleanup actions. Hide the button once resolved and keep all
overflow buttons aligned. Show the unresolved count beside the dialog title. The continuous
list exposes every issue with its file name, reason and selectable path. File Explorer
selects a file or opens a directory. Retry checks one entry and keeps the list near that entry.
Retry all covers the entire source, including entries that have not been displayed.
Stop preserves completed work. Refresh the remaining issues without starting playback,
rebuilding the queue or advancing a paused folder scan.
Keep the folder list free of inline issue summaries. A single unreadable file does not fail
the rest of the scan.

Use a silent decode check during import. A playable file with unreadable tags remains in
the library. When decoding is confirmed unavailable, keep a new file in scan issues only.
Keep an existing song dimmed with a Retry action and exclude it from new playback queues
until a successful retry or rescan. Report recovered songs once when pending review ends.
If the catalog cannot open, show recovery in place of the empty-library prompt.

Display original tag text and user-entered names. Fall back to the original filename when a title
is absent. Artwork comes from admitted embedded or local sources; placeholder artwork is visibly
generic. Source registration does not move, rename or duplicate the original collection.

Song information opens from a song row's menu, a queue entry or the Now playing title
context menu. Show artwork, original tags, duration, file location, size and available audio
properties in one selectable, read-only dialog. Include the play count for a catalog song.
Resolve moved entries at invocation. When
a file is offline, show the stored details and mark the file unavailable.
The edit action follows the [tag editing contract](personal-library.md#tag-editing).
Returning from a single edit refreshes the information dialog. Returning from a batch
restores keyboard access to the selected rows.

Use a connected row of five tabs with a distinct selected shape. Drop the
count, optional icons or labels as necessary to keep every tab reachable.
Icon-only tabs retain tooltips and accessible names. Tab and song highlights change
shape and color together without changing the position of the label.

Keep songs in rows. An artist has a monogram, a genre has a patterned poster,
and a folder has a tabbed sleeve. Symbols come from existing names and tags.
They have no effect on audio analysis or playback.
Use square album covers with a single-line title and artist or folder below.
The Albums tab can display a record beside the grid or the grid on its own.
Compact windows stack the record above the grid or track list. Open a cover
to see its tracks. Use the arrows or drag the sleeve to turn to another album
in the same order. A cancelled drag returns to the same album. Turning again while
the record is moving continues from its visible position. Back returns to the
originating view in one step. A record turn leaves playback, the queue and the
search scope intact.

Library subviews share an optically centered empty-state layout with an icon, title and action guidance.

All library tabs share one catalog and queue. Switching rail destinations, including Settings,
clears the query, result details and search filters. Keep the active library tab, directory path
and browsing position. Expanding or collapsing the rail leaves search intact.
Loading, an empty library, no search results and unavailable sources have separate states and
actions appropriate to the current operation. Unimplemented capabilities do not appear as working
controls in a delivered stage.

### Collections and synchronization

- Folders is the last Library tab. The root grid shows registered sources. Folder tiles
  show up to four distinct covers. Fill unused cells with music notes or folder icons
  according to the songs and subfolders in that directory. Keep the name on the left and
  any warning and menu buttons on the right below the artwork. Hover reveals the full path.
  Inside a directory, keep the path and actions below the tabs. Show a dropdown only
  when it has direct subfolders. It lists the next level in the current sort order.
  Ancestor and subfolder menus share the same height limit and scroll internally.
  Show the Open in File Explorer arrow on a disk folder's row during hover or keyboard
  focus. Reserve its space so the menu stays still.
  Show only the current folder's songs in the content area when present. Otherwise list
  the subfolders as a grid. Keep the count, locator and sorting beside the tabs. Use one
  row below for Back, breadcrumbs, Play all and Shuffle. Switch playback actions to icons
  with tooltips as space narrows.
  Keep the current folder name visible when earlier levels collapse into a menu.
  Selecting a song queues only playable siblings. The two folder actions include playable
  descendants.
- Album identity combines the album name and containing folder. Order by disc, then track
  number, then title by default. Present explicit multiple credits in each matching group.
  Keep the chosen order separately for each Library tab.
- The search menu always offers one result type (songs by default, albums, artists, genres
  or folders) and one scope (Current or Library). Match all search terms within one name
  of the selected type, ignoring case. Songs use the displayed title, including a filename
  used as the title when tags are missing. Folders use the directory name alone.
  At the top level, select Current by default.
  Both scopes cover the entire catalog there. Inside a collection, default to Library and
  let Current limit results to the starting collection, including subdirectories.
  Retain that scope in result details. Show the selected type and count in the existing header.
  Clearing the query restores the prior tab or directory. Selecting a song uses the ordered
  song results. Changing filters, browsing and catalog updates leave the current queue intact.
- Update registered folders in the background. Dim missing songs and unavailable sources,
  exclude them from new queues and allow the original directory to reconnect. The source
  menu offers relocation for offline roots. Only allow cleanup for accessible roots.
  Confirm the folder and count separately for missing songs and confirmed unplayable files,
  including files rejected on import. Preserve originals, readable songs with incomplete
  tags and unrelated entries. Check dismissed files again after they change.

## Playback queue and feedback

Selecting a song in Library creates a queue from all playable songs in the displayed collection in its current
order and starts at the selected song. A failed collection read preserves the
existing queue and audio and provides retry. A newer selection supersedes an unfinished read.

The action next to Shuffle appends the same playable songs as Play all in collection order,
including subfolders for a folder. In selection mode it appends only the selected playable
songs in list order. Appending preserves the current entry and playback position.

The queue supports play-next, append, reorder, remove and clear. Duplicate songs remain separate
entries. The displayed order is the actual playback order; play-next remains immediately upcoming
when shuffle is enabled or changed. Shuffle retains the current entry and rearranges upcoming songs.
Previous retraces visits first. When no earlier visit remains, it moves to the preceding
available queue entry, including when playback starts in the middle of a collection.
Next advances regardless of single-song repeat;
natural completion follows the selected off, repeat-all or repeat-one mode.

Removing the current entry or clearing the queue leaves its audio playing and changes only the
remaining schedule. Completion must not reinsert or repeat a detached song. Missing or invalid
media is skipped within a finite traversal. When no eligible upcoming entry remains, playback
stops with retry available. Output, backend startup and other operation failures stop instead of
being treated as a sequence of bad files.

Open the queue from the playback bar in either browsing or Now playing. It sits beside the main
content only when both retain adequate space. At constrained widths, both browsing and Now playing
use an inset overlay without hiding or resizing the underlying view. Clicking the overlay scrim
closes it. Opening the queue centers its current entry as far as the list bounds allow.
In a song list or the queue, highlight the current row and show a locate action in the
header only when that row is outside the viewport. In Folders the same control can also
return from another directory or the source list to the current song’s parent, restoring
its path to the registered root. The action centers the row without changing playback,
switching tabs, clearing search or moving the other list.
Closing the panel or pressing Escape returns focus to the bar's queue control.
Escape closes an open queue before leaving Now playing. Pointer dragging and keyboard-accessible
move actions change the same queue order.

Animate queue entry from the right and exit toward the right with Expressive spatial motion and a
separate opacity effect. Switching between overlay and inline layouts animates the main content's
reserved space and the scrim while retaining one panel. Reversing mid-transition continues from
the displayed position and velocity. The panel keeps its scroll position when moving between
browsing and Now playing, resizing, or reopening without a current entry. Closing disables
its input immediately and returns focus; reduced motion changes directly to the final layout.

Transport uses the admitted Expressive IconButton variants: a prominent filled primary play/pause
action, tonal previous/next actions, and standard low-emphasis shuffle/repeat toggles. Preserve component-owned
hover, press, focus, selected and disabled states, and the compact two-row playback-bar layout.

Align the queue header and divider with the library tab row. Show the title and count in “首”
on the left. Keep Clear and Close together at the right edge, with Close outermost.

Place the queue position before each cover. On the current entry, replace the number
with a three-bar indicator and highlight the row. The bars move during playback
and freeze while paused, buffering or using reduced motion.
Failed rows show their short status and an inline retry action. Keep the track title in its normal
text color; apply the status color only to the failure text.

| Failure | Status text | Status color |
| --- | --- | --- |
| Missing or invalid media | 无法读取 | Gray, `onSurfaceVariant` |
| Playback operation | 无法播放 | Gray, `onSurfaceVariant` |
| Audio output | 无法输出 | Red, `error` |
| Playback backend startup | 无法启动 | Red, `error` |

Align all floating Material SnackBars to the left edge of the visible playback bar, 12 dp
above it and up to 480 dp wide. Use the seek lane in the mini player and the content panel's
left edge when there is no playback bar. Scans, updates, suggestions and playback messages
share this placement.
Coalesce consecutive skips into the same notice instead of stacking notifications. A current
failure that stops playback takes precedence over earlier skip feedback. The notice offers
View queue or Retry as appropriate; a new failed retry produces feedback again. Queue rows retain
failure details and retry after the transient notice closes. Keep aggregate error banners out of
the queue header and error rows out of the playback bar. Notices do not steal focus or block
transport controls.

## Now playing

Clicking the cover/title area in the bottom bar opens Now playing; clicking it again returns to the
preceding browsing context. The top-left back action and Escape also return. Returning does not
change the queue or playback.
Focus returns to the entry control. Opening a different album or artist remains an explicit action.

At adequate widths, show artwork and track information on the left and lyrics on the right.
Center the artwork and information group vertically and size the artwork to the available space.
Lyrics use the remaining vertical space rather than a fixed-height viewport. Bound the overall
content width on large displays to keep the two columns visually connected.
Place the artist and album together below the title. Split the credits across
lines when they need more width. Keep the title selectable on one line,
use an ellipsis for overflow and show the full title on hover. Offer Copy only when text
is selected. Omit Select all from the menu. Keep the keyboard selection shortcuts.
The title context menu offers file selection in Explorer, individual metadata fields
and a one-line copy in title - artist - album order. Omit unavailable fields and their
separators. Match the icon, spacing and motion of list menus and size the menu to the
longest action. Outside clicks dismiss it without consuming the click. Escape dismisses
the menu before the player.
In the side-by-side layout, align the current lyric line's center with the artwork center. The lyric toolbar aligns with the top of the queue area.
At constrained widths, reflow into one column with reachable playback controls. Long original
titles, artwork absence and increased text scale must remain usable.

The queue uses the adaptive supporting area described above. An overlay preserves the underlying
Now playing layout and blocks its input until closed. Keep the full queue height; align the lyric
area to its top.
The now-playing bottom bar has no separate lyrics button: lyrics are the default
supporting content when available, not a separate destination or toggle.

The bar owns play/pause, previous/next, seek, shuffle/repeat and volume controls. Seeking previews
the requested position and publishes the committed seek through the application session. Rapid
track and seek requests cannot restore stale song information or progress.

Artwork-derived color is limited to Now playing, including its bottom playback bar. Returning
to library browsing or settings restores the application scheme for the bar. Missing or invalid
artwork uses the current Ame scheme, and the System/Light/Dark choice remains independent.

Clicking the track information expands the complete mini-player container into Now playing;
returning reverses that transition. The artwork moves independently between the small and large
cover while source controls fade out and destination content fades in. Page content retains its
final layout instead of scaling together. Keep the transition within the Windows shell.
The complete playback bar changes width with the same transition between its browsing and
now-playing bounds. Its controls retain their size and reflow within the changing width.
Reduced motion keeps the same navigation and focus result without the transition.

## Lyrics

- Keep the lyric viewport free of scrollbars while retaining wheel, drag and keyboard browsing.
- Scrolling or using the arrow keys reveals a single time and play button fixed
  to the right of the lyric focus. Only the time changes as lines pass the focus.
  Reserve its space throughout playback. Pointer hover leaves selection unchanged.
  Keep the toolbar on one row so returning to the current lyric cannot shift the focus.
  Activating it starts playback from the selected time, even when paused. Clicking the lyric
  text or seeking with the keyboard preserves playback state. All three use the same
  offset-corrected target and restore visible focus.
- Follow the active timestamp during playback, seeking and track changes, applying the saved
  per-track offset. Highlight the current line while adjacent lines remain readable.
- The lyric pane has a Style button and, for timed lyrics only, an Offset button.
  Each opens its own dialog and resets independently. Offset applies to one track in 0.1-second steps.
  Changes apply immediately. Show save errors and Retry inside the
  open dialog. Track replacement closes the track-bound dialog, and
  stale actions cannot change the new track. Keep the lyric toolbar aligned with the artwork top;
  the artwork and track-information area stays fixed and has no scroll container. Its cover fits
  the available height, including short windows.
- Mouse-wheel movement eases between positions. Mouse dragging uses native inertial scrolling;
  touchpad input retains native handling. Both forms keep lyric line clicks available.
- Wheel, drag and keyboard browsing suspend automatic following. Retain the
  user's position while input is active; restart the inactivity deadline after each manual input.
- After five seconds without manual interaction, smoothly return to the active playback line and
  resume following. An explicit Return to current lyrics action resumes immediately.
- Clicking a timestamped line seeks to that time and resumes following. A seek or track change
  replaces any pending return target; disposed or hidden lyric views retire their timers/listeners.
- Untimed lyrics remain manually scrollable without a synthetic active line. Missing lyrics and
  explicitly known instrumental tracks have distinct empty states. Absence of lyrics alone does
  not establish that a track is instrumental.
- The lyric focus border appears for Tab traversal and up/down keyboard navigation. Pointer
  interaction hides it; a modifier key alone does not show it. Keyboard operations remain available.
- Reduced motion preserves the same final positions and feedback without animated scrolling.

## Material styles and motion

Use the official [Material styles](https://m3.material.io/styles) as the production baseline for
color roles, typography, shape, elevation, state layers and motion. Use paired content/surface
roles and validate text contrast when artwork-derived colors are introduced.

[Expressive motion](https://m3.material.io/styles/motion/overview/how-it-works) guides transitions:
spatial springs for position, size and shape; effects springs for opacity and color. Choose the
speed by the component's scope. Interruption continues from the displayed state, and reduced-motion
preferences preserve functional feedback. Enabling Material 3 alone does not establish that a
particular Flutter component implements Expressive motion; inspect the pinned SDK before adding
an application-owned substitute.

## Interaction acceptance

Each delivered workflow must cover its entry, operation, result, recovery and return path. Check
pointer and keyboard access, Escape behavior, focus restoration, window resizing, text scaling,
long metadata, absent artwork/lyrics and reduced motion where applicable. A screenshot or passing
widget build does not replace operating the integrated workflow.

The [verification workflow](../development/verification.md#stage-exit-review) owns the stage gate
and evidence requirements.
