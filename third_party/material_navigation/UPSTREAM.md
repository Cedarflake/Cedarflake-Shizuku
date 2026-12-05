# material_navigation 0.1.1

Source: [published 0.1.1 package](https://pub.dev/packages/material_navigation/versions/0.1.1),
from [kacpmu/material_navigation](https://github.com/kacpmu/material_navigation).
The published archive SHA-256 recorded in the original lockfile is
`8c0b9aa8febb979d3638fa35461877b302868ddbce1f631dce5ab46f944661db`.

The local copy includes the upstream `lib`, `pubspec.yaml` and unchanged MIT `LICENSE`.
It retains the original navigation components, animation controller, input, semantics,
modal dismissal and focus lifecycle.

## Local patch

Only `lib/src/navigation_rail.dart` differs from the published source:

- Inline rail width follows the existing raw spring instead of the monotonically settled
  animation. Width stays non-negative, including when a closing spring undershoots.
- Modal content width follows the same raw spring, bounded by zero and the existing
  `modalOvershoot` width limit. Surface motion and modal retirement are unchanged.
- `NavigationRailHandle.spatialAnimation` exposes the existing controller's read-only
  animation for slot geometry. The existing `expandAnimation` contract stays bounded and
  settled for opacity, curves and destination reveals.
- The unused settled inline-width animation is removed.

Upstream 0.1.1 filters spring overshoot from the inline width and public expansion progress.
Its public motion/style configuration cannot opt into unfiltered spatial progress. This patch
keeps that change at the component boundary rather than adding another application controller.

Remove this copy when an upstream release exposes equivalent spatial geometry support.
Restore the hosted dependency and verify inline/modal expansion, reversal, slot layout,
keyboard focus and reduced motion before removing the patch.
