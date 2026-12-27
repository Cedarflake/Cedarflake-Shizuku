import 'package:material_ui/material_ui.dart';

/// Each overlay needs its own traversal parent. If two portal identifiers
/// merge, Flutter can omit a visible menu or deliver an orphan on hover.
class OverlayTraversalBoundary extends StatelessWidget {
  const OverlayTraversalBoundary({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      Semantics(container: true, explicitChildNodes: true, child: child);
}
