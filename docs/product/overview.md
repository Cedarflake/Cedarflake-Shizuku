# Shizuku product scope and requirements

Status: accepted functional scope and regular-player interaction baseline

## Scope and platform

Shizuku is a local music catalog and playback application for Windows, Linux and macOS. Functional scope covers
indexing, browsing, playback sessions, personal collections and operating-system integration.
Supported Windows versions and processor architectures require technical admission.

Library roots are registered through explicit folder selection. [Personal collections](personal-library.md)
also retain songs in the library. Catalog data, settings and caches use application-scoped
storage. Runtime configuration and distribution must be independent of
development paths, source collections and unbundled developer tools.

The [roadmap](../roadmap.md) owns delivery order. The
[architecture decision](../architecture/0001-flutter-application-boundaries.md) owns implementation
boundaries, and the [candidate registry](../development/dependency-candidates.md) lists dependency options.

## Capabilities

| Area | Required behavior |
| --- | --- |
| Music library | Folder registration/import, incremental scanning and automatic synchronization, including interruption, source unavailability and relocation. Locate and retry individual scan issues or retry all issues for one source. |
| Metadata and artwork | Read and display song tags, artwork and file properties. Preserve original languages and keep derived artwork separate from durable data. Explicit tag edits update the source file. |
| Browsing | Tracks, albums, artists, genres and folders, with sorting and immediate track/album/artist search. |
| Formats | MP3, FLAC, WAV, AAC, Opus and Ogg as baseline fixtures; validate their actual containers and codecs during backend admission. |
| Playback | Play/pause, seek, independent volume, sequential and shuffled playback, track and queue repeat. Adjust speed from 0.5× to 2× with pitch correction enabled by default and a direct return to 1×. |
| Queue | Play next, reorder, remove and clear, with predictable current-track and previous/next behavior. |
| Output | Output-device selection, disconnection handling and replacement recovery. |
| Listening quality | Gapless playback, crossfade, loudness handling, equalizer presets, preamp gain and clipping protection. |
| Personal collections | Playlist creation/editing, M3U/M3U8 import/export, and track/album favorites. |
| Lyrics | Embedded lyrics and local LRC, synchronized scrolling, manual browsing and timing-offset adjustment. |
| History | Recently played music and play counts. |
| Restoration | Playback queue, current position, volume, available settings and window state; recover after interrupted execution. |
| Windows integration | Media keys, system media controls, global shortcuts, a resident tray and configurable closing behavior. |
| Player forms | Regular, mini and fullscreen players. |
| Personalization | Themes, artwork-derived colors, typography and lyric styling. |

## Required presentation surfaces

The following surfaces are required. The [interaction specification](interaction.md) owns the
accepted navigation, regular-player layout, now-playing entry/return and lyric-following behavior.

- Home: continue listening, recently played and recently added music.
- Library groups tracks by album, artist and genre.
- Folders provides source management and directory browsing.
- Favorites groups liked songs and saved albums.
- Playlists: user-created collections.
- Now playing: artwork, lyrics and the playback queue.
- Settings covers playback, audio effects, output and sync, appearance, window controls, shortcuts and application information.

The regular window includes a persistent bottom playback control bar. Component and motion
baselines follow the architecture decision, with established Material icons. Presentation contracts
must cover keyboard access, focus, text scaling and reduced-motion behavior.

## Quality constraints

- Transitions: bounded command latency and no unintended clicks, decoder stalls or silence;
  acceptance includes continuous-album fixtures.
- Library scale: bounded scan work, query windows and rendering; acceptance measures input and
  search latency while background indexing is active.
- Queue consistency: mutations preserve defined current-track, upcoming-order and navigation rules.
- Lyric synchronization: seeking and manual scrolling preserve the configured timing offset and
  provide a defined return to the active line.
- Artwork: image quality, color transitions and text contrast remain consistent across layouts.
- Playback continuity: scrolling, animation and library work do not interrupt audio delivery.

Each stage defines measurable budgets for its delivered behavior and representative fixtures.
Ame's measurements are reference evidence, not acceptance results for Shizuku.

## Scope boundaries

Desktop targets are Windows, Linux and macOS. Initial Linux and macOS qualification
covers Linux x64 and Apple silicon respectively. Other operating systems and cross-device
account or library synchronization are outside the committed delivery scope.

Windows MSI and portable builds check GitHub for updates after startup by default.
Users can turn off automatic checks and check manually. Download and restart are
separate user actions. The unsigned MSIX uses Windows package management and
does not offer a direct replacement. Application-level backup and file associations
remain separate decisions.

Cataloging, retrying inspections, viewing song information and playback preserve source files.
Saving an explicit tag edit is the only media write in scope. Revalidate the selected file before
saving, preserve audio and unrelated tags, and refresh the catalog after a successful write.
Unsupported or read-only files remain viewable. File organization and deletion are out of scope.
Local music and extracted third-party artwork are excluded from distribution.
