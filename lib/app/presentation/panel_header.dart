import 'package:material_ui/material_ui.dart';

/// Shared baseline for adjacent browsing and queue surfaces.
class PanelHeader extends StatelessWidget {
  const PanelHeader({required this.child, this.divider = true, super.key});
  final bool divider;
  static const extent = 56.0;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Stack(
      alignment: Alignment.bottomCenter,
      children: [
        if (divider) const Divider(height: 1),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: extent - 8),
          child: child,
        ),
      ],
    ),
  );
}
