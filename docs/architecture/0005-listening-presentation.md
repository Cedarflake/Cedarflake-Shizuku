# Listening details and presentation

Status: accepted implementation boundary

## Ownership

PlaybackSession and PlaybackController retain queue and engine ownership. ListeningController
observes track replacement and owns media-detail loading plus per-song lyric offset state.
It permits one read in flight and coalesces subsequent selections to the latest request.
Retirement detaches playback observations and joins the outstanding read; stale results
cannot publish to a new track or a disposed owner.

LocalListeningDetailsReader runs the shared read-only audio adapter on a separate isolate.
It reads embedded artwork independently of the catalog preview cache. A UTF-8 LRC file with
the same basename takes precedence over embedded lyrics. Sidecars are bounded to 256 KiB
and lyric documents to 5,000 source lines. File checks exclude reparse points and cloud-only
inputs. Errors in optional details do not stop the audio session.
The media sources and their tags remain unchanged.

NativeLyricOffsetStore hashes the stable [catalog identity](0003-local-library-storage.md)
for nativeapi Preferences. Explorer playback can start before the catalog is ready.
Only the current file adopts a matching catalog identity. An offset edited while waiting
takes precedence. Unindexed files use a separate normalized Windows path key. The original path setting is
a read-only fallback for eligible entries, including when a folder has moved. A saved zero
takes precedence over the fallback. Values remain bounded to +/-60 seconds. Save failure
retains the active offset and permits retry.

## Artwork color

Use material_color_utilities 0.13.0 (Apache-2.0), the package already used by Material UI.
QuantizerCelebi and Score select a seed; ColorScheme.fromSeed uses the official `content`
variant to produce paired semantic roles in the currently selected brightness. This retains
the artwork seed's chroma instead of applying tonalSpot's fixed pastel palette, including
for low-chroma artwork. Material still adjusts tones for role contrast. The installed
material_ui 1.14.0 color-scheme example and
[DynamicSchemeVariant API](https://api.flutter.dev/flutter/material/DynamicSchemeVariant.html)
provide this supported configuration. No application palette algorithm is introduced.
The installed material_ui 1.14.0 image-color implementation and example were inspected;
its helper omits disposal of temporary Image/Picture handles. The adapter instead decodes
at most 112 by 112 pixels, releases ImageInfo in finally and runs the official quantizer
outside the UI isolate. One extraction and four retained results bound the presentation cache.
Re-selecting the same in-flight provider can publish that valid result; other stale results
cannot change the displayed color. Missing/invalid covers inherit the application scheme.
While the next cover or its seed is loading, retain the displayed color. Publish the new seed
directly when ready; only confirmed missing or invalid artwork restores the inherited scheme.

Only the now-playing page and its playback bar receive artwork-derived color. Returning
to the library or settings restores the Ame application scheme for the bar. Theme brightness
remains independent. IconButton variants own their foreground/background role pairing;
a page-wide IconTheme color must not override filled-button foreground colors.

## Track replacement

TrackArtwork retains its displayed provider while the next cover is unknown or decoding.
One ImageStream subscription observes readiness and is detached on replacement or disposal;
stale frames cannot replace the current selection. The existing bounded Image providers own
decoding and rendering. Confirmed absence or decode errors transition to the generic artwork.

Flutter 3.50.3 supports exact and fit resizing. For square crops, the
[image provider](https://api.flutter.dev/flutter/painting/ImageProvider-class.html) delegates
loading to the file or memory provider and sets the decoder's short edge to the requested
physical size. It preserves aspect ratio and leaves small sources at native resolution.
The cache key combines the source key and target edge. The mini player and playback bar
request twice the displayed maximum edge to preserve fine detail.

Flutter AnimatedSwitcher composes cover and metadata changes over 300 ms. New artwork fades
over the still-visible old cover, including cache hits. Outgoing content has no pointer, focus
or semantic actions; the current content owns layout. Reduced motion applies the final content
directly. AnimatedTheme continues to interpolate the listening page, bar and supporting colors.
Transport retains its Material IconButton during loading and transitions only the inner content.
Theme notifications do not reset playback-position prediction.
The artist and album share a line when their measured width fits. Interpolate the
metadata height when credits need another line. Artwork and the lyric anchor follow
that height together.

## Lyrics and navigation

flutter_lyric 4.1.0 (MIT) owns LRC parsing, timestamp selection, scrolling, line transitions,
five-second return and offset-corrected pointer seek. Public configuration supplies Material
styles, start alignment, disabled countdown, no post-scroll snap and the accepted resume delay.
The selection foreground reads the viewport's `anchorY` and the selected line's seek
position separately. One button stays at the anchor even during inertia and reversals.
Reserve the trailing gutter before manual scrolling begins.
Shizuku adds keyboard selection/seek and selection semantics around that view, passes the
existing playback timeline and combines disableAnimations with reduceMotion. Hidden views
detach progress, and the component retires its scroll/ticker/timer resources. Untimed lyrics
use normal scrollable text; missing lyrics never imply that a recording is instrumental.
Playback position notifications rebuild the lyric region only. Artwork, metadata measurement
and page layout observe track/details changes independently from the playback clock.

The pinned lyric view owns its ScrollController and exposes no wheel-motion parameter.
Its scrollAnimation setting controls follow/line navigation, while Flutter pointerScroll moves
immediately. External controller-based wheel packages cannot attach through that public API.
The shared ShizukuScrollBehavior therefore uses Flutter's public ScrollableDetails controller and
PointerSignalResolver to add a scoped wheel input adapter. A translucent sibling listener retains
native pointer dispatch to the lyric view. One DrivenScrollActivity keeps its ticker across
wheel events. Each same-direction update retargets a critically damped ScrollSpringSimulation
from the displayed position and velocity. Reversal drops the pending distance and velocity.
Pointer input, invalidated targets, hidden views and retirement cancel the activity.
Lazy extent estimates retain valid motion.
Reduced motion uses native immediate wheel movement. Enabling mouse in dragDevices reuses
Flutter's existing ballistic scrolling.

MaterialApp applies that same adapter to vertical browsing, queue and settings views while
retaining Material's scrollbar. LyricsScrollBehavior only opts out of scrollbars and enables
mouse dragging. Existing ScrollController ownership, lazy lists and ReorderableListView remain
unchanged. Controller-replacing wheel packages cannot also serve the lyric view's private controller;
the shared adapter reuses the existing verified extension instead of adding another scrolling system.

The library and queue measure two-line rows at the current text scale so scrollbar jumps
can skip intervening rows. Flutter's thumb drag reports zero activity velocity. TrackListPhysics
therefore also uses the distance of a drag update to recommend deferring uncached artwork
for a frame. Image and the queue's artwork resolver both use ScrollAwareImageProvider, which
can return cached images immediately and drop requests for rows that have left the tree.

The accepted official mini-player example expands the complete playback container, moves the
artwork independently, and fades text and controls between layouts. OpenContainer 3.0.0 scales
its complete destination through an internal FittedBox without a supported opt-out, so it does
not provide this content behavior. Use Flutter's public PageRouteBuilder, RectTween,
FadeTransition and a small CustomClipper<RRect> to compose the accepted pattern. The custom
boundary only clips the animated container; page content keeps its final viewport constraints.
The route owns the animation clock and uses the Material emphasized curve. Reduced motion
sets both route durations to zero; disabling motion while open removes the route through the
public Navigator API.

The local Navigator stays inside WindowFrame and has its own HeroControllerScope. A standard
Hero moves the browsing-bar artwork to the large now-playing artwork; the now-playing bar has
no matching Hero. The two routes have separate bar/focus resources, while the queue transfers
its single presentation and scroll owner. Queue presentation retains its Expressive transition.
Route-local view resources do not create another audio owner.
During entry, SnapshotWidget retains the browsing queue's last painted frame before the live queue
moves into the incoming route. The page's container transition then covers that frame naturally.
The workspace guards the one-frame capture against repeated entry, owns its SnapshotController,
and releases the raster when the transition completes, is dismissed or the workspace retires.
Reduced motion skips capture; no second interactive queue, focus tree or scroll owner is created.
Queue drag feedback uses ReorderableListView.proxyDecorator with the same rounded row shape
and surface. The static equalizer glyph has no playback animation API; a small decorative painter
uses AnimationController for three bars, with playback, visibility and reduced-motion gating.
The existing Material list retains drag handling, focus, semantics and elevation motion.
OverlayPortal.overlayChildLayoutBuilder positions the queue at the content's right edge in both
layout modes. Wide layouts reserve space for it; constrained layouts use a full-page ModalBarrier.
Separate Expressive spatial/effects clocks interpolate the reserved space and scrim at layout
changes without reparenting the panel. The persistent FocusScope uses closed-loop traversal only
for the modal layout and receives focus when the layout becomes modal. Entry and exit move toward
and away from the right edge without clipping the panel at the content boundary. The panel stays
opaque during spatial motion; its exit distance reaches the overlay's outer edge, including the
margin outside centered content. Only the modal scrim uses the separate effects clock.
The queue is mounted once in the portal and retires with its page semantics.
Both artwork endpoints share a Hero flightShuttleBuilder that interpolates their displayed
corner radii using the existing flight animation and keeps one fixed decode size during flight.
The large artwork uses the same bounded decode size across responsive layouts and queue motion;
layout dimensions do not create a new artwork cache key on each animation frame.
On return, SnapshotWidget freezes the outgoing queue before its live presentation transfers back
to browsing. The reverse route transition reveals that live destination throughout the animation;
no empty queue slot remains until the final frame. The two snapshot controllers retain at most one
source frame each, release it on completion and skip capture with reduced motion. The outgoing page
retains its tickers until the route finishes; its input and semantics are disabled immediately.
The now-playing bar uses the same route animation to interpolate its horizontal layout insets
from the measured browsing-bar bounds to the now-playing bounds. AnimatedBuilder and Padding
perform real layout at each width; no additional animation controller or horizontal scaling of
the controls is introduced. Return measurements refresh after the browsing route is laid out,
including changes to the window size while Now playing was open. The two bar endpoints retain
separate keys and focus nodes; the queue keeps a single scroll and presentation owner.

During restore, retain the mini layout until the host publishes the larger viewport. Keep
regular content at its last normal size during the intervening frames.

In mini, one reversible animation widens the play surface and separates the volume track
at the thumb. A local `SliderTrackShape` supplies the changing corners and gap without
the stock endpoint dot. The [Material UI Slider](https://pub.dev/documentation/material_ui/latest/material_ui/Slider-class.html)
keeps its handle, gestures, keyboard actions and semantics. Only the active control group
accepts input during the transition.

The regular bar can preview a time without moving the thumb. Material UI 1.14.0
positions its value indicator at the thumb. For pointer hover, use the wave track's
[painted bounds](https://api.flutter.dev/flutter/material/SliderTrackShape/getPreferredRect.html)
to map the cursor to time, and keep the readout within the bar. This readout has no
input or semantics. During a drag the slider's own value indicator takes over.

## Accessibility lifecycle

Each playback Slider has its own `Semantics(container: true)` boundary. Material UI 1.14.0
keeps the value-indicator OverlayPortal mounted even when the indicator is not visible;
merging the two slider anchors can discard a traversal-parent identifier in the selected SDK.
Each workspace page owns a local `Overlay.wrap` inside its visibility/semantics boundary,
so portal children enter and retire with their anchors. The container transition uses
`alwaysIncludeSemantics` while fading; the workspace still excludes the inactive page.
These public compositions retain the admitted sliders, their input, focus and semantics.
No global semantics suppression, SDK patch or replacement tooltip is introduced.

## Evidence

- [Material Color Utilities](https://github.com/material-foundation/material-color-utilities/tree/main/dart)
- [Material UI image-color API](https://pub.dev/documentation/material_ui/1.14.0/material_ui/ColorScheme/fromImageProvider.html)
- [flutter_lyric 4.1.0](https://pub.dev/packages/flutter_lyric/versions/4.1.0)
- [Flutter PageRouteBuilder](https://api.flutter.dev/flutter/widgets/PageRouteBuilder-class.html)
- [Flutter ScrollBehavior](https://api.flutter.dev/flutter/widgets/ScrollBehavior-class.html)
- [Flutter pointer signal resolver](https://api.flutter.dev/flutter/gestures/PointerSignalResolver-class.html)
- [Flutter DrivenScrollActivity](https://api.flutter.dev/flutter/widgets/DrivenScrollActivity-class.html)
- [Flutter traversal-parent merge issue](https://github.com/flutter/flutter/pull/190344)
- [Flutter FadeTransition semantics](https://api.flutter.dev/flutter/widgets/FadeTransition/alwaysIncludeSemantics.html)
- [Flutter Hero](https://api.flutter.dev/flutter/widgets/Hero-class.html)
- [Flutter SnapshotWidget](https://api.flutter.dev/flutter/widgets/SnapshotWidget-class.html)
- [Flutter OverlayPortal layout](https://api.flutter.dev/flutter/widgets/OverlayPortal/OverlayPortal.overlayChildLayoutBuilder.html)
- [Official mini-player transition video](https://firebasestorage.googleapis.com/v0/b/design-spec/o/projects%2Fgoogle-material-3%2Fimages%2Flyfrf9ld-GM3-Transitions-TransitionPatterns-3-6-v01.mp4?alt=media)
- [OpenContainer source](https://github.com/flutter/packages/blob/animations-v3.0.0/packages/animations/lib/src/open_container.dart)

The Material 3 page requires JavaScript. Its linked official transition video was inspected
frame by frame for both opening and closing; the implementation uses that observed pattern
and the public Flutter APIs above.
