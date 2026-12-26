import 'package:material_ui/material_ui.dart';

/// Align a dropdown's trailing edge with its trigger without measuring labels.
class TrailingMenuAnchor extends StatelessWidget {
  const TrailingMenuAnchor({
    required this.builder,
    required this.menuChildren,
    required this.semanticLabel,
    this.controller,
    this.childFocusNode,
    this.gap = 0,
    this.endPadding = 0,
    this.reservedPadding,
    this.style,
    this.onOpen,
    this.onClose,
    super.key,
  });

  final MenuAnchorChildBuilder builder;
  final List<Widget> menuChildren;
  final MenuController? controller;
  final FocusNode? childFocusNode;
  final double gap;
  final double endPadding;
  final EdgeInsetsGeometry? reservedPadding;
  final String semanticLabel;
  final MenuStyle? style;
  final VoidCallback? onOpen;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final direction = Directionality.of(context);
    // MenuAnchor attaches the panel's leading edge to the chosen point.
    // Reverse only its growth direction, keeping controls and labels native.
    return Directionality(
      textDirection: direction == TextDirection.ltr
          ? TextDirection.rtl
          : TextDirection.ltr,
      child: MenuAnchor(
        childFocusNode: childFocusNode,
        controller: controller,
        style: (style ?? const MenuStyle()).copyWith(
          alignment: AlignmentDirectional.bottomStart,
        ),
        alignmentOffset: Offset(-endPadding, gap),
        reservedPadding: reservedPadding,
        crossAxisUnconstrained: false,
        semanticLabel: semanticLabel,
        onOpen: onOpen,
        onClose: onClose,
        animated:
            !MediaQuery.disableAnimationsOf(context) &&
            !MediaQuery.reduceMotionOf(context),
        menuChildren: [
          for (final item in menuChildren)
            Directionality(textDirection: direction, child: item),
        ],
        builder: (_, menu, child) => Directionality(
          textDirection: direction,
          // Hovering the trigger again must not give its tooltip the menu's
          // first Escape. Keep the name available while the hint is hidden.
          child: MergeSemantics(
            child: Semantics(
              tooltip: menu.isOpen ? semanticLabel : null,
              child: TooltipVisibility(
                visible: !menu.isOpen && TooltipVisibility.of(context),
                child: Builder(
                  builder: (context) => builder(context, menu, child),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
