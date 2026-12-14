import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

class ActionMenuButton extends StatefulWidget {
  const ActionMenuButton({
    required this.tooltip,
    required this.children,
    this.controller,
    this.icon = const Icon(Symbols.more_vert_rounded),
    super.key,
  });
  static const double extent = 48;

  final String tooltip;
  final MenuController? controller;
  final Widget icon;
  final List<Widget> children;

  @override
  State<ActionMenuButton> createState() => _ActionMenuButtonState();
}

class _ActionMenuButtonState extends State<ActionMenuButton> {
  final _focus = FocusNode();

  @override
  Widget build(BuildContext context) => MenuAnchor(
    childFocusNode: _focus,
    controller: widget.controller,
    alignmentOffset: Offset(-MediaQuery.textScalerOf(context).scale(128), 0),
    animated:
        !MediaQuery.disableAnimationsOf(context) &&
        !MediaQuery.reduceMotionOf(context),
    menuChildren: widget.children,
    // Keep tooltip layout valid when a hovered row enters the keep-alive cache.
    builder: (context, controller, _) => SizedBox.square(
      dimension: ActionMenuButton.extent,
      child: Align(
        child: IconButton(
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
