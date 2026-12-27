# material_navigation 0.1.1

Source: [published 0.1.1 package](https://pub.dev/packages/material_navigation/versions/0.1.1),
from [kacpmu/material_navigation](https://github.com/kacpmu/material_navigation).
The published archive SHA-256 recorded in the original lockfile is
`8c0b9aa8febb979d3638fa35461877b302868ddbce1f631dce5ab46f944661db`.

The local copy includes the upstream `lib`, `pubspec.yaml` and unchanged MIT `LICENSE`.
It retains the original navigation components, animation controller, input, semantics,
modal dismissal and focus lifecycle.

## Local patch

Local changes in `lib/src/navigation_rail.dart`, `lib/src/navigation_motion.dart`
and `lib/src/navigation_destination.dart`:

- The spring uses Flutter's `snapToEnd` to finish at the exact target. This preserves
  overshoot during motion and prevents residual rail width from affecting layout
  after a window resize.

- Inline rail width follows the existing raw spring instead of the monotonically settled
  animation. Width stays non-negative, including when a closing spring undershoots.
- Modal content width follows the same raw spring, bounded by zero and the existing
  `modalOvershoot` width limit. Surface motion and modal retirement are unchanged.
- `NavigationRailHandle.spatialAnimation` exposes the existing controller's read-only
  animation for slot geometry. The existing `expandAnimation` contract stays bounded and
  settled for opacity, curves and destination reveals.
- `NavigationRailStyle.widthForDestinations` exposes the existing automatic fit
  calculation on a resolved style. The title bar and queue can share the rail's target
  width before its animation starts.
- The unused settled inline-width animation is removed.
- `pinLeading` defaults to the upstream pinned header. Disabling it gives the leading
  widget the current rail width so an end-aligned button stays inside the hit-test
  bounds of both the inline rail and the modal overlay.
- An optional `railIndicatorBuilder` resolves the indicator and its foreground from
  each destination's selection progress. The same controller drives width, opacity
  and icon fill. Keep the ink response bounds fixed and bypass the indicator's
  separate 100 ms fade, which can retire the ink before a 200 ms exit finishes.
  Destinations without a builder retain the upstream indicator.
- Setting the selection duration to zero also completes an in-progress selection.

Upstream 0.1.1 filters spring overshoot from the inline width and public expansion progress.
Its public motion/style configuration cannot opt into unfiltered spatial progress. This patch
keeps that change at the component boundary rather than adding another application controller.

Remove this copy when an upstream release supports equivalent spatial geometry, full-width headers
and independent destination indicators.
Restore the hosted dependency and verify inline/modal expansion, reversal, slot layout,
keyboard focus and reduced motion before removing the patch.
