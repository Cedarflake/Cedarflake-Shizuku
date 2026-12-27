import 'package:flutter/physics.dart';
import 'package:material_ui/material_ui.dart';

import '../motion/browse_motion.dart';

/// The same focus and ink surface follow the label across width changes.
class ExpandingPlayButton extends StatefulWidget {
  const ExpandingPlayButton({
    required this.expanded,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.minimumHeight = 40,
    this.loading = false,
    super.key,
  });

  final bool expanded;
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final double minimumHeight;
  final bool loading;

  @override
  State<ExpandingPlayButton> createState() => _ExpandingPlayButtonState();
}

class _ExpandingPlayButtonState extends State<ExpandingPlayButton>
    with SingleTickerProviderStateMixin {
  double get _target => widget.expanded ? 1 : 0;
  late final _width = AnimationController.unbounded(
    vsync: this,
    value: _target,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceBrowseMotion(context)) _width.value = _target;
  }

  @override
  void didUpdateWidget(ExpandingPlayButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.expanded == oldWidget.expanded) return;
    if (reduceBrowseMotion(context)) {
      _width.value = _target;
      return;
    }
    _width.animateWith(
      SpringSimulation(
        Springs.expressiveFastSpatial,
        _width.value,
        _target,
        _width.velocity,
        snapToEnd: true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: widget.onPressed,
    style: FilledButton.styleFrom(
      padding: EdgeInsets.zero,
      disabledBackgroundColor: widget.loading
          ? Theme.of(context).colorScheme.primary
          : null,
      disabledForegroundColor: widget.loading
          ? Theme.of(context).colorScheme.onPrimary
          : null,
      minimumSize: Size(40, widget.minimumHeight),
    ),
    child: Tooltip(
      message: widget.expanded ? '' : widget.label,
      excludeFromSemantics: true,
      child: Semantics(
        label: widget.label,
        excludeSemantics: true,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedBuilder(
              animation: _width,
              builder: (context, _) {
                final t = _width.value.clamp(0.0, 1.0);
                return Padding(
                  padding: EdgeInsetsDirectional.only(start: 8 + 8 * t),
                  child: SizedBox(
                    height: 40 - 8 * t,
                    child: BrowseSwap(
                      identity: widget.icon,
                      alignment: Alignment.center,
                      child: Icon(widget.icon, size: 24 - 6 * t, fill: 1),
                    ),
                  ),
                );
              },
            ),
            SizeTransition(
              axis: Axis.horizontal,
              fixedCrossAxisSizeFactor: 1,
              alignment: AlignmentDirectional.centerStart,
              sizeFactor: _width,
              child: Padding(
                padding: const EdgeInsetsDirectional.only(start: 8, end: 16),
                child: _label(context),
              ),
            ),
            const SizedBox(width: 8),
          ],
        ),
      ),
    ),
  );

  Widget _label(BuildContext context) {
    return BrowseSwap(
      identity: widget.label,
      alignment: AlignmentDirectional.centerStart,
      resize: true,
      child: Text(widget.label, maxLines: 1, softWrap: false),
    );
  }

  @override
  void dispose() {
    _width.dispose();
    super.dispose();
  }
}
