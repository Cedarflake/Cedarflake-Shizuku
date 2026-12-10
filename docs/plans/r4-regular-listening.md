# R4 regular listening experience

Status: implementation complete; final desktop qualification remains open in
[R4 acceptance](../acceptance/r4-regular-listening.md).

## Outcome and scope

Connect the accepted cover-and-lyrics listening page to real local media, keeping the
existing playback session, transport, queue and window behavior. Artwork-derived colors
apply only to the now-playing page, including its playback bar. The bar uses the
application scheme again when browsing the library or settings. Browsing, navigation and settings
retain the current Ame color scheme; missing artwork falls back to that scheme. Theme
brightness remains controlled by the existing System/Light/Dark preference.

## Reuse and boundaries

- Existing metadata reader, bounded artwork, local-file checks and playback session.
- Material UI 1.12.0 themes, image rendering, menus and buttons. Its image-color source
  does not dispose the temporary Image/Picture handles. Use the same official Material
  Color Utilities 0.13.0 quantizer/score with bounded decoding and explicit disposal;
  generate semantic colors with ColorScheme.fromSeed. No custom palette algorithm.
- flutter_lyric 4.1.0 (MIT) for real LRC parsing, timed rendering, manual browsing and
  five-second return. Its public offset, seekPosition and follow APIs remain the owners
  of lyric timing. Plain untimed text uses a normal scroll view. Supply Material styling,
  keyboard access and the combined reduce-motion preference through public APIs.
- A listening-details workflow owns bounded read requests and rejects stale publication.
  File/metadata reads run outside the UI isolate. User lyric offsets are durable data,
  separate from cover caches, keyed by normalized Windows file path; R5 move reconciliation transfers proven moves.

## Implementation sequence

1. Add bounded media-detail reading and per-track lyric-offset persistence; connect one
   latest-request owner to playback without adding filesystem/theme policy to the engine.
2. Integrate artwork seed extraction once per current cover and scope the resulting
   theme to the now-playing route and its bar. Reuse the root scheme for missing/broken covers.
3. Build the accepted wide cover-left/lyrics-right view and narrow reflow. Keep the
   bottom transport and queue navigation intact. Local same-basename LRC takes priority
   over embedded lyrics; lack of lyrics does not imply an instrumental track.
4. Integrate lyric scrolling, seek, offset adjustment, persistence/retry and retirement.
5. Follow the official mini-player container-transform example: the full bar expands into
   Now playing, the cover is a shared element, and destination content fades without page-wide
   scaling. Compose Flutter route, Hero and clipping primitives; retain host window controls,
   synchronized bar width and queue/focus return behavior.
6. Run affected behavior/lifetime checks and the real window entry, playback, lyric
   interaction, return and narrow-window flows before closing the stage.

## Acceptance

- Track replacement during reads/quantization cannot publish old artwork or lyrics;
  work and decoded media are bounded and retire on shutdown.
- Real embedded metadata and local LRC are read without source writes; unavailable,
  malformed and oversized inputs leave playback usable and have appropriate recovery.
- Manual browsing returns after five seconds; repeated input renews that delay. Line
  seek, slider seek, pause, track change, hidden view and reduced motion stay coherent.
- Saved offsets reload for the same track; a failed save offers retry and retains the
  active adjustment. Untimed and absent lyrics have truthful states.
- Cover colors affect only the now-playing page and its bar in both brightness modes.
  Returning to browsing restores the application color scheme.
- Queue, keyboard return focus, window resize and the existing transport remain usable.

## Evidence owners

Public APIs: https://pub.dev/packages/flutter_lyric/versions/4.1.0 and its published
source; https://github.com/material-foundation/material-color-utilities/tree/main/dart;
installed material_ui 1.12.0 color_scheme.dart and dynamic_content_color.0.dart example.
Durable behavior belongs in the interaction specification; technical admission belongs
in the architecture/dependency owners.
