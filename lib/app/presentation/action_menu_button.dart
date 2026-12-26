import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import 'trailing_menu_anchor.dart';

class ActionMenuButton extends StatefulWidget {
  const ActionMenuButton({
    required this.tooltip,
    required this.children,
    this.controller,
    this.anchorKey,
    this.icon = const Icon(Symbols.more_vert_rounded),
    super.key,
  });
  static const double extent = 48;

  final String tooltip;
  final MenuController? controller;
  final GlobalKey? anchorKey;
  final Widget icon;
  final List<Widget> children;

  @override
  State<ActionMenuButton> createState() => _ActionMenuButtonState();
}

class _ActionMenuButtonState extends State<ActionMenuButton> {
  final _focus = FocusNode();

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: ActionMenuButton.extent,
    // Keep the row slot stable while anchoring to the actual button bounds.
    child: Align(
      child: TrailingMenuAnchor(
        key: widget.anchorKey,
        semanticLabel: widget.tooltip,
        gap: 4,
        childFocusNode: _focus,
        controller: widget.controller,
        menuChildren: widget.children,
        builder: (context, controller, _) => IconButton(
          focusNode: _focus,
          tooltip: widget.tooltip,
          onPressed: () =>
              controller.isOpen ? controller.close() : controller.open(),
          icon: widget.icon,
        ),
      ),
    ),
  );

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }
}
