import 'package:material_ui/material_ui.dart';

import 'overlay_semantics.dart';

/// Align a dropdown's trailing edge with its trigger without measuring labels.
class TrailingMenuAnchor extends StatelessWidget {
  const TrailingMenuAnchor({
    required this.icon,
    required this.menuChildren,
    required this.semanticLabel,
    this.buttonKey,
    this.buttonStyle,
    this.isSelected,
    this.tooltip,
    this.controller,
    this.childFocusNode,
    this.gap = 0,
    this.endPadding = 0,
    this.reservedPadding,
    super.key,
  });

  final Widget icon;
  final Key? buttonKey;
  final ButtonStyle? buttonStyle;
  final bool? isSelected;
  final String? tooltip;
  final List<Widget> menuChildren;
  final MenuController? controller;
  final FocusNode? childFocusNode;
  final double gap;
  final double endPadding;
  final EdgeInsetsGeometry? reservedPadding;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final direction = Directionality.of(context);
    // MenuAnchor attaches the panel's leading edge to the chosen point.
    // Reverse only its growth direction, keeping controls and labels native.
    return Directionality(
      textDirection: direction == TextDirection.ltr
          ? TextDirection.rtl
          : TextDirection.ltr,
      child: OverlayTraversalBoundary(
        child: MenuAnchor(
          childFocusNode: childFocusNode,
          controller: controller,
          style: const MenuStyle(alignment: AlignmentDirectional.bottomStart),
          alignmentOffset: Offset(-endPadding, gap),
          reservedPadding: reservedPadding,
          crossAxisUnconstrained: false,
          semanticLabel: semanticLabel,
          animated:
              !MediaQuery.disableAnimationsOf(context) &&
              !MediaQuery.reduceMotionOf(context),
          menuChildren: [
            for (final item in menuChildren)
              Directionality(textDirection: direction, child: item),
          ],
          builder: (_, menu, _) => Directionality(
            textDirection: direction,
            // A tooltip and a menu must not merge their overlay traversal parents.
            // Put the name on the button while its hover hint yields Escape.
            child: OverlayTraversalBoundary(
              child: IconButton(
                key: buttonKey,
                focusNode: childFocusNode,
                style: buttonStyle,
                isSelected: isSelected,
                tooltip: menu.isOpen ? null : tooltip ?? semanticLabel,
                onPressed: () => menu.isOpen ? menu.close() : menu.open(),
                icon: Semantics(
                  tooltip: menu.isOpen ? semanticLabel : null,
                  child: icon,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
