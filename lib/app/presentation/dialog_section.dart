import 'package:flutter/physics.dart';
import 'package:material_ui/material_ui.dart';

/// Keep one dialog surface while its active pane and natural dimensions change.
class DialogSection extends StatefulWidget {
  const DialogSection({required this.section, required this.child, super.key});

  final Object? section;
  final Widget child;

  @override
  State<DialogSection> createState() => _DialogSectionState();
}

class _DialogSectionState extends State<DialogSection>
    with SingleTickerProviderStateMixin {
  late final _opacity = AnimationController(vsync: this, value: 1);
  bool get _instant =>
      MediaQuery.disableAnimationsOf(context) ||
      MediaQuery.reduceMotionOf(context);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_instant) _opacity.value = 1;
  }

  @override
  void didUpdateWidget(DialogSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.section != widget.section && !_instant) {
      // Keep only the current form registered for Escape, shortcuts and input.
      _opacity.animateWith(
        SpringSimulation(Springs.standardFastEffects, 0, 1, 0, snapToEnd: true),
      );
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedSize(
    duration: _instant ? Duration.zero : Durations.medium1,
    curve: Easing.standard,
    child: FadeTransition(opacity: _opacity, child: widget.child),
  );

  @override
  void dispose() {
    _opacity.dispose();
    super.dispose();
  }
}
