# ADR 0002: Windows application foundation

- Status: Accepted
- Date: 2026-12-03

## Context

The initial application needs a reproducible Windows shell, Material components, Chinese product
text and an explicit shutdown owner. Dependency admission follows the current stage's needs;
metadata, persistence and audio are evaluated in their own stages.

## Decision

Target Windows 10/11 x64 initially. Pin Flutter 3.50.3 stable at
`493b58a7f990b9f69491a0116208c713946ece77`, with Dart
`3.14.3` and engine content hash `c2f14115add05f48beb96e5b5fbd13086b6e8dd7`.
Use the SDK's generated Windows runner and commit the application dependency lockfile.

[Flutter 3.50.2](https://github.com/flutter/flutter/blob/3.50.3/CHANGELOG.md#3502) brought
the Windows ANGLE/D3D11 concurrency fix to stable. The
[3.50.3 engine](https://github.com/flutter/flutter/blob/3.50.3/engine/src/flutter/shell/platform/windows/egl/manager.cc#L389-L396)
protects the shared D3D11 context during concurrent raster presentation and texture uploads.
This removes the need to pin a prerelease framework. CI reads the same `.fvmrc` as FVM.
Use the matching engine, Dart SDK, generated files and dependency lockfile together.

| Dependency | Version | Responsibility | License |
| --- | --- | --- | --- |
| `material_ui` | 1.14.0 | Official Flutter Material components and localization delegates | BSD-3-Clause |
| `material_navigation` | 0.1.1 | Expressive navigation rail built on Material UI | MIT |
| `material_symbols_icons` | 4.2960.0 | Established Google rounded symbols | Apache-2.0 |
| [ShizukuSeek](../../assets/icons/LICENSE.txt) | Material Symbols Rounded 2.960 | Two 15-second glyphs adapted from the 5- and 10-second symbols on the [24dp icon grid](https://m3.material.io/styles/icons/designing-icons), with weight 300 and optical size 24 | Apache-2.0 |
| `window_manager` | 0.7.0 | Native window actions, drag/resize regions and Windows snap target | MIT |

Flutter's built-in Material import is deprecated in the selected SDK; use the official
[`material_ui` package](https://pub.dev/packages/material_ui) rather than maintaining equivalent
controls. Keep `window_manager` types in the window module.
[WindowDragRegion](../../lib/app/window/window_drag_region.dart) supplies the host window for
native title-bar gestures in the frame, navigation, license page and mini player. Each layout
reserves its own drag space outside interactive controls. Tests drive the same application
controller through a small external window contract.

Use the same [MenuAnchor](https://api.flutter.dev/flutter/material/MenuAnchor-class.html)
and MenuItemButton components for the song title and list actions. The
[selection builder](https://api.flutter.dev/flutter/material/SelectionArea/contextMenuBuilder.html)
supplies the selection's Copy command and the pointer location. Position the anchor at
the pointer and call `open()` so Material UI 1.14.0 can animate in either direction.
Keep the anchor inside the title's focus tree so hovering over a command preserves the
selection. Exclude menu labels from selection.
The Windows adapter runs Shell operations off the UI isolate. Use
[SHOpenFolderAndSelectItems](https://learn.microsoft.com/windows/win32/api/shlobj_core/nf-shlobj_core-shopenfolderandselectitems)
for an existing file and the Shell explore verb for an existing directory.

Use `material_navigation` 0.1.1 for one Expressive navigation rail with inline and modal expansion.
The installed Material UI 1.14.0 rail still implements the baseline variant; its extended mode
does not provide the accepted indicator and label transition. Do not swap a rail for a drawer.
The [official specification](https://m3.material.io/components/navigation-rail/specs) and
the candidate's published API/source establish this capability gap.

The pinned MIT package depends only on Flutter and Material UI. It is a young community package,
so isolate its types in library presentation and re-evaluate it when Material UI provides the
Expressive rail. Inspect the pub.dev 0.1.1 archive rather than assuming its older repository main
is equivalent: the release includes modal keyboard dismissal, focus restoration and semantics.
Application composition supplies the menu, standard FAB and bottom settings icon button through
its slots, using the rail's own animation. Pass zero-duration motion when reduced animation is requested.
Keep the menu in the `leading` slot and the standard extended FAB in its own
`floatingActionButton` slot. The local `pinLeading: false` option gives the header real layout
and hit-test bounds across the rail. Upstream pins this slot to the collapsed width, which
prevents an end-aligned collapse action. Use the same menu button and focus node throughout
the transition. The import icon stays anchored while its label reveals with the rail.
Use the component's destination measurement with the brand and import widths as the
minimum. Share the resolved width with the search bar and queue breakpoint calculation.
Validate the package's modal and scaled-text behavior in the integrated application before
accepting an upgrade.

The local 0.1.1 patch preserves the existing spring's spatial overshoot for rail and FAB width.
The published component filters width and public expansion progress into a monotonic 0..1
range, with no configuration to retain the spring's settling motion. Its new read-only
`spatialAnimation` exposes the same controller for geometry; opacity and destination reveals
keep the bounded progress. The original input, focus and modal retirement remain unchanged.
Selection uses each destination's existing controller. The rail-wide indicator style would
also recolor a departing item when the selection changes. Resolve the fill, foreground and
shape per destination, including during reversal. Keep the full indicator footprint for ink
responses while its painted width changes. A zero selection duration settles active transitions.
[Upstream provenance and patch scope](../../third_party/material_navigation/UPSTREAM.md)
identify the unchanged MIT source and the condition for restoring the hosted dependency.

`WindowController` owns window subscriptions and deduplicates close requests. Application work
registered at the composition boundary must finish before native close. Error feedback permits a
failed shutdown to be retried; a UI widget does not own backend lifetimes.
The native adapter removes its close interceptor before submitting the final close, and restores
it if submission fails. Removing an interceptor after submission would cancel its queued native
deferral. A successful submission keeps controls in the closing state until Windows exits.

The window adapter keeps the last normal rectangle and maximized state together in a
native preference. Moving and sizing coalesce over 400 ms. Closing flushes pending changes.
Choose the work area with the largest intersection and fit the normal rectangle to it
before maximizing. Recenter an off-screen rectangle on the first available display.
An isolated test catalog leaves the normal window preference untouched.

PlayerWindow selects the presentation of the same native window. Mini has its own saved frame
and size constraints. Fullscreen and mini geometry never replace the regular placement.
The application host suspends visual tickers when hidden and keeps the session alive. Native
close and the caption use one decision before retirement. Direct tray exit resolves any open
close prompt and joins the same shutdown. A failed tray initialization disables hiding.

The nativeapi shortcut manager routes registered combinations through its event listener.
Reserve a new binding before saving and retiring the previous one. Failed registrations remain
editable after restart. The application owns only its own registrations and releases them on
exit. The Windows media session owns hardware media commands.
The Windows host uses `nativeapi` 0.6.3 for the
[cover thumbnail](https://learn.microsoft.com/windows/win32/api/dwmapi/nf-dwmapi-dwmseticonicthumbnail).
Its toolbar API publishes each addition separately and retries registration on every
change. Explorer can retain just the first visible button. The window runner waits
for [TaskbarButtonCreated](https://learn.microsoft.com/windows/win32/shell/taskbar-extensions)
and [registers all four buttons together](https://learn.microsoft.com/windows/win32/api/shobjidl_core/nf-shobjidl_core-itaskbarlist3-thumbbaraddbuttons).
It updates those slots until Explorer recreates the taskbar item. The runner
caches the latest valid batch for recreation and sends clicks only for a
successfully published batch. Dart retains the matching actions across a failed
submission, retries on refresh and ignores clicks for superseded batches or
retired sessions. Dart owns the queue and favorite actions, labels and glyphs.

Flutter's `gen-l10n` generates messages and Material UI delegates from the ARB resources.
The [appearance settings](../product/interaction.md) own the language choice. The controller
stores it alongside the font and lyric style. The tray uses Flutter's locale resolution with
the same generated locales as `MaterialApp` and updates its native menu in place, including
while the main window is hidden.

## Alternatives and consequences

The default Windows title bar does not match the accepted integrated application chrome. Reusing
the package's drag and maximize regions preserves native title-bar behavior. Windows edge
resizing remains with `nativeapi`'s hidden-title-bar implementation. Its 0.6.3 implementation
removes the top non-client band, placing the entire sizing target inside the visible window.
On systems supporting
[`DWMWA_BORDER_MARGINS`](https://learn.microsoft.com/en-us/windows/win32/api/dwmapi/ne-dwmapi-dwmwindowattribute),
the runner retains the native top sizing band after the plugin's `WM_NCCALCSIZE` processing and
positions DWM's thin outline at the client inset. This preserves the full system resize target
outside each visible edge without painting a thick top border. Dimensions use per-window DPI
system metrics; maximize, minimize and frameless transitions restore default border placement.

Install the subclass after native window initialization, request frame recalculation, and remove
it on destruction. Enable it only when the DWM attribute succeeds; unsupported systems retain
the plugin's original frame behavior. A local ABI declaration permits older Windows SDK builds
without assuming runtime support. Remove this narrow native correction when the admitted plugin
provides equivalent behavior. Do not overlay `DragToResizeArea` on application content.
Readonly title text and unused caption space share the move region; interactive controls
retain separate hit targets. Material controls retain keyboard/focus and
semantic behavior. A broader state-management dependency is unnecessary for this shell.

The Windows runner selects `UIThreadPolicy::RunOnSeparateThread` so that animation
and accessibility updates run independently of native input. On the default merged
thread, sustained [Flutter wake-ups](https://github.com/flutter/flutter/issues/173843)
can keep [posted messages ahead of keyboard and mouse input](https://learn.microsoft.com/windows/win32/api/winuser/nf-winuser-getmessagew).
The runner retains the standard blocking message loop and stops dispatching when a
synchronous close destroys the window, even if a plugin message is already queued.
Pass the host's window to `MaximizeButtonArea`. A late frame must not enumerate
windows and synchronously query titles while the platform thread joins Flutter.
Start the form transition on a fresh frame after the destination layout and its
queued resize vsync. Earlier timestamps can predate the visible surface.

[Flutter 3.50.3](https://github.com/flutter/flutter/blob/3.50.3/engine/src/flutter/shell/platform/windows/flutter_windows_engine.cc#L381-L387)
warns that separate UI threads will be removed. Retire this setting once the default
passes the [SDK regression checks](../development/verification.md#flutter-sdk-upgrades).
If the SDK removes the option, verify the replacement before adopting that SDK.

The current `window_manager` major version uses `nativeapi`; its locked native artifacts and
runtime behavior require an actual Windows build and interaction check. Windows 10 compatibility
and clean-machine distribution still require R9 qualification.

## Windows overlay accessibility

Keep the SDK accessibility bridge active. An [OverlayPortal](https://api.flutter.dev/flutter/widgets/OverlayPortal-class.html)
paints in an overlay but participates in traversal at its anchor. Merging a menu
and its button tooltip can discard a portal identifier. Give competing portals
separate [traversal boundaries](../../lib/app/presentation/overlay_semantics.dart).
Keep the trigger named and focusable when its tooltip yields to an open menu.
Do not wrap a row's independent actions in the row's own tooltip.

During a rail transition, retire the departing pane from traversal when it stops
accepting input. Removing pointer actions alone can regroup a song and its controls
under a temporary node. Expose the incoming pane when navigation commits, even if
the fade reaches zero opacity on that frame. Keep the rail and player available.

The [Windows bridge](https://github.com/flutter/flutter/blob/3.50.3/engine/src/flutter/shell/platform/common/accessibility_bridge.cc#L50-L119)
detaches moved subtrees before attaching the new descendants. An invalid update
can outlive the offending frame. Preserve the native Material controls and
verify both incremental updates and the [tree Windows can read](../development/verification.md#windows-accessibility).
Reconsider local boundaries when the pinned SDK handles simultaneous portals
and their removal through the same checks.

## Validation and replacement

Formatting, analysis, controller/widget checks, Windows shell interaction and Release launch/close
checks passed; the [R0 acceptance record](../acceptance/r0-foundation.md) owns the evidence and its limits.
The window contract and shared presentation boundaries permit replacing the native adapter or
upgrading Material without changing library and playback policy.

## Single-instance activation

The Windows runner coordinates one primary process per user session before creating the Flutter
engine. Use a named mutex and a bounded `WM_COPYDATA` handoff to a message-only window. The receiver
copies and accepts the request before acknowledging it; the secondary process exits successfully
only after acknowledgement. Startup and shutdown races have bounded waits and explicit failure.
Retain pending requests until the Dart activation owner is ready. Isolated acceptance catalogs use
a separate instance namespace so tests do not activate a user's normal player.

[NativeActivationSource](../../lib/app/activation/native_activation_source.dart) validates the
whole batch before delivering an immutable ordered list of at most 32 requests with at most
64 arguments each. [ActivationController](../../lib/app/activation/activation_controller.dart)
activates the window once per nonempty batch and selects the last supported local audio path.
A focus-only request preserves playback. Only a selected path triggers capture of the regular
session before [temporary playback](0004-basic-playback.md#session-recovery-and-history).
The playback controller retains latest-request authority and joined backend retirement.
External tracks have no catalog identifier; opening them does not register a library source.
Stop accepting activation before playback shutdown, and retain the process lock until the native
window has been destroyed.

The already-transitive `nativeapi` 0.6.3 single-instance API was inspected. Its boolean result does
not distinguish successful secondary delivery from transport failure, and the Windows transport
has no acknowledgement. Use the narrow runner bridge until an admitted maintained API provides
bounded, acknowledged forwarding and startup buffering. No additional native dependency is required.

## Library motion

Rail destinations fade through the panel surface. Change the active destination at
the fade boundary so only one page can handle shortcuts or own the browser. Keep the
player, navigation and window controls outside the transition.

Library uses the [Material tab bar](https://pub.dev/documentation/material_ui/1.14.0/material_ui/TabBar-class.html)
for selection and keyboard navigation. Keep the tab controller with the strip so
a change in motion preferences retires its listeners without resetting the list.
Both Library and Favorites use a clipped
pair of [SlideTransition](https://api.flutter.dev/flutter/widgets/SlideTransition-class.html)
panes. A horizontal page viewport can respond to a descendant's
[ensureVisible](https://api.flutter.dev/flutter/widgets/Scrollable/ensureVisible.html)
request and expose a different tab from the active catalog query. Only the current
pane accepts input, focus, semantics and cover flights. A reversal continues from
the displayed positions. Retire the departing pane when the transition ends.

For albums, artists, genres and folder levels within Library or search, keep the
heading in place. [Slide](https://api.flutter.dev/flutter/widgets/SlideTransition-class.html)
the new list in the direction of travel and fade it in when its query completes.
Query changes fade without a directional cue. Use one scroll controller and locator
per section. While results are pending, keep the visible rows inert.

Home keeps one scroll view per section below the pinned resume card and headings.
As the content narrows, the active pane expands and its neighbor slides out of view.
The same panes move horizontally between compact tabs. Only visible destinations
participate in input, focus and shared cover flights.

Recently played uses the same prototype row and lazy list as other song lists.
On promotion, [remap mounted rows by song ID](https://api.flutter.dev/flutter/widgets/SliverChildBuilderDelegate/findChildIndexCallback.html)
and translate their hit regions with the painted rows. Limit motion to the visible
prefix and its cache. Reuse a single row per song so menus, selection and accessible
actions remain attached to the same track.

For shaped controls, `ShapeHitRegion` filters pointer input before the original
control handles it. Use the control's own shape or, for a tab strip with shared
input handling, the [painted decorations](https://api.flutter.dev/flutter/painting/BoxDecoration/hitTest.html).
The native widget retains gesture recognition, keyboard focus and semantics.

Each collection grid chooses a column count from its own viewport, artwork and actions.
Flutter's fixed-count delegate lays out settled rows. During a column change, a shared
[SliverGridLayout](https://api.flutter.dev/flutter/rendering/SliverGridLayout-class.html)
moves the hit areas with the tiles and limits layout to the viewport and cache.
Keep the relative scroll position across reflow. Reduced motion uses the destination
geometry immediately.

A [local Navigator](https://docs.flutter.dev/cookbook/effects/nested-nav) limits the
[container transform](https://m3.material.io/styles/motion/transitions/transition-patterns)
to the content panel when opening a playlist or an album from Home or Favorites.
Reuse the [player's fixed-layout clip](0005-listening-presentation.md)
and let Hero move the cover independently. Both endpoints remain on screen, so use
[emphasized easing](https://m3.material.io/styles/motion/easing-and-duration/applying-easing-duration)
in each direction. Opening takes 500 ms and collapsing takes 300 ms. Match the visibility
of the grid and details to the container bounds to keep text clear of the moving edge.
Playlist details use a [pinned header](https://api.flutter.dev/flutter/widgets/SliverPersistentHeader-class.html).
The scroll position drives the header and cassette sizes together. Keep the collapsed height clear
when locating a track. Album details retain the record while the track pane scrolls.
LibraryBrowser projects the shelf and track IDs under the same catalog revision and sort.
A filtered shelf belongs to its search. PersonalLists resolves personal albums by catalog key.
The view owns the turn animation and decorative grooves, cassette reels and genre prints.
The sleeve and disc label share a decoded cover. Keep rotation inside the
[Hero](https://api.flutter.dev/flutter/widgets/Hero-class.html) so its bounds remain
axis-aligned during the flight. Use the same collection placeholder in the grid, flight
and sleeve so a missing or undecodable cover retains its proportions at both handoffs.
Read the live sleeve tilt during flight. The cassette carries its resolved face, lift
and reel phase with it. In Favorites, the panel width and playback controls share
one expansion value. Keep the angle of the arrow and artwork on a separate hover
and focus animation so reversing either interaction preserves the current pose.

Use [AnimatedSwitcher](https://api.flutter.dev/flutter/widgets/AnimatedSwitcher/switchOutCurve.html)
for track text. Interrupting a partial fade reverses its entrance, which can leave
all cover layers translucent. Album and player artwork therefore keep an opaque
base under one [FadeTransition](https://api.flutter.dev/flutter/widgets/FadeTransition-class.html).
A reversal uses the same two images. A third request settles the blend toward the
nearer endpoint while retaining only the newest pending frame. Reduced motion
shows the latest available image immediately.

Keep a single [Dialog](https://api.flutter.dev/flutter/material/Dialog-class.html) surface
across song information and tag editing. Dialog inset animation follows system insets.
[AnimatedSize](https://api.flutter.dev/flutter/widgets/AnimatedSize-class.html) follows
the active panel's natural size. Fade the incoming panel with the fast effects spring.
The editor retains the draft while only the active panel handles input and Escape.

Reduced motion preserves the destination and scroll state without the transition.

## Playlist interaction

Keep action input, focus and accessibility on Material controls. Only the artwork changes
faces during selection. Reduced motion presents the new face immediately. The visible order
owns the selection so scrolling a row offscreen cannot lose it.

Use [SliverReorderableList](https://api.flutter.dev/flutter/widgets/SliverReorderableList-class.html)
with its drag listeners and automatic edge scrolling. A viewport-only boundary prevents
dragging past visible rows. Constrain the proxy to the complete sliver extent through
[dragBoundaryProvider](https://api.flutter.dev/flutter/widgets/SliverReorderableList/dragBoundaryProvider.html).
Default range maintenance leaves a valid old offset in place when the taller header returns,
which can move the selected row out of view. The playlist's
[dimension adjustment](https://api.flutter.dev/flutter/widgets/ScrollPhysics/adjustPositionForNewDimensions.html)
compensates for this header change and preserves the shared thumb-drag behavior.

## Supporting-panel motion

`material_ui` 1.14.0 exposes the official [Expressive spring tokens](https://pub.dev/documentation/material_ui/latest/material_ui/Springs-class.html)
but has no adaptive animated supporting-pane component. `SupportingLayout` owns that layout's
transition using Flutter animation controllers and the library's default spatial/effects springs.
It retains outgoing content until motion settles, continues from current value/velocity on reversal,
and excludes closing content from pointer, focus and semantics. Reduced motion snaps to the target.
Hidden pages disable their ticker subtree and retire their retained panel before another page
attaches the same queue controller. `PlaybackWorkspace` owns queue scroll/focus and a native
`PageStorageBucket`; the list's `PageStorageKey` restores position across those presentations.

Playback transport opts into `StyleVariant.material3Expressive` locally through `IconButtonTheme`,
following the installed `icon_button.4.dart` example and [official IconButton guidance](https://developer.android.com/develop/ui/compose/components/icon-button).
The library supplies its shapes, state colors and pressed feedback. Its button shape transition
currently uses the Material duration/curve implementation; do not describe it as spring-driven.
No replacement button input, custom state-layer painting or additional animation dependency is used.
