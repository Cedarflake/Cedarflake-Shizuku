import 'package:material_ui/material_ui.dart';

class ScrollTooltipDismissal extends StatefulWidget {
  const ScrollTooltipDismissal({required this.child, super.key});

  final Widget child;

  @override
  State<ScrollTooltipDismissal> createState() => _ScrollTooltipDismissalState();
}

class _ScrollTooltipDismissalState extends State<ScrollTooltipDismissal> {
  bool _scheduled = false;

  Future<void> _dismissAfterLayout() async {
    _scheduled = true;
    await WidgetsBinding.instance.endOfFrame;
    _scheduled = false;
    if (mounted) Tooltip.dismissAllToolTips();
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification is ScrollStartNotification ||
              notification is ScrollUpdateNotification ||
              notification is OverscrollNotification) {
            Tooltip.dismissAllToolTips();
            // Scrolling can place another button under a stationary pointer.
            // Mouse tracking enters that button after layout in the same frame.
            if (!_scheduled) _dismissAfterLayout();
          }
          return false;
        },
        child: widget.child,
      );
}
