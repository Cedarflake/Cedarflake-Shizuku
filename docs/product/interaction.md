# Application layout and interaction

Status: accepted regular-player interaction baseline

This document owns layout and interaction decisions. The [product overview](overview.md) owns
functional scope; the [roadmap](../roadmap.md) owns implementation order. The exploratory sketch is
a discussion reference, not production code, a pixel specification or evidence of implemented features.

## Application shell

- Use Flutter Material 3 components, shared color/type/shape roles and Material Symbols Rounded.
  Icons use a thin rounded appearance, with filled selected states where the symbol supports them.
- Use a custom application title area integrated with the Material surface. Place the application
  identity in the ordinary window chrome. Preserve Windows drag, resize, maximize/restore, system
  menu and window controls. The now-playing content header has no additional Shizuku wordmark.
- Primary destinations are Home, Library, Favorites and Playlists. Settings sits at the bottom of
  the navigation rail. Songs, Albums, Artists, Genres and Folders are Library subviews.
- The rail has a menu control and a prominent folder-import action below it. A collapsed rail
  displays labels below icons; an expanded rail displays labels beside icons. At constrained widths,
  expanded navigation overlays content with a scrim, closes on selection/Escape and restores focus.
- Search belongs to the browsing header. Import belongs to the rail and Music sources settings.
  Each entry invokes the same source-registration workflow.
- The bottom playback bar persists across browsing and the full now-playing presentation. The
  application session owns playback independently of navigation and widget lifetime.

## Browsing and import

Folder selection cancellation leaves the library unchanged. Accepted imports immediately show an
operation state with progress, a working cancel action and accessible completion/failure feedback.
The library stays usable during scanning. File-level inspection failures remain visible in an
operation summary; a single unreadable file does not fail all other files.

Display original tag text and user-entered names. Fall back to the original filename when a title
is absent. Artwork comes from admitted embedded or local sources; placeholder artwork is visibly
generic. Source registration does not move, rename or duplicate the original collection.

Navigation preserves the active library subview, search/filter context and reading position.
Loading, an empty library, no search results and unavailable sources have separate states and
actions appropriate to the current operation. Unimplemented capabilities do not appear as working
controls in a delivered stage.

## Now playing

Clicking the cover/title area in the bottom bar opens Now playing. The top-left back action or
Escape returns to the preceding browsing context. Returning does not change the queue or playback.
Focus returns to the entry control. Opening a different album or artist remains an explicit action.

At adequate widths, show artwork and track information on the left and lyrics on the right.
At constrained widths, reflow into one column with reachable playback controls. Long original
titles, artwork absence and increased text scale must remain usable.

The queue opens on demand in the supporting area. Closing it restores the lyric view. The
now-playing bottom bar has no separate lyrics button: lyrics are the default content, not a
separate destination or toggle. A queue-close action and Escape remain available. Escape closes
an open supporting panel before leaving Now playing.

The bar owns play/pause, previous/next, seek, shuffle/repeat and volume controls. Seeking previews
the requested position and publishes the committed seek through the application session. Rapid
track and seek requests cannot restore stale song information or progress.

## Lyrics

- Follow the active timestamp during playback, seeking and track changes, applying the saved
  per-track offset. Highlight the current line while adjacent lines remain readable.
- Wheel, scrollbar dragging and other manual scrolling suspend automatic following. Retain the
  user's position while input is active; restart the inactivity deadline after each manual input.
- After five seconds without manual interaction, smoothly return to the active playback line and
  resume following. An explicit Return to current lyrics action resumes immediately.
- Clicking a timestamped line seeks to that time and resumes following. A seek or track change
  replaces any pending return target; disposed or hidden lyric views retire their timers/listeners.
- Untimed lyrics remain manually scrollable without a synthetic active line. Missing lyrics and
  explicitly known instrumental tracks have distinct empty states. Absence of lyrics alone does
  not establish that a track is instrumental.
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
