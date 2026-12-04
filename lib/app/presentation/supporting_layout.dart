import 'package:flutter/physics.dart';
import 'package:material_ui/material_ui.dart';

class SupportingLayout extends StatefulWidget {
  const SupportingLayout({required this.child, this.panel, super.key});
  final Widget child;
  final Widget? panel;

  @override
  State<SupportingLayout> createState() => _SupportingLayoutState();
}

class _SupportingLayoutState extends State<SupportingLayout>
    with TickerProviderStateMixin {
  late final _spatial = AnimationController.unbounded(
    vsync: this,
    value: widget.panel == null ? 0 : 1,
  );
  late final _effects = AnimationController.unbounded(
    vsync: this,
    value: widget.panel == null ? 0 : 1,
  );
  late Widget? _panel = widget.panel;
  bool _motionEnabled = false;
  bool get _open => widget.panel != null;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motionEnabled =
        TickerMode.valuesOf(context).enabled &&
        !MediaQuery.disableAnimationsOf(context) &&
        !MediaQuery.reduceMotionOf(context);
    if (!_motionEnabled) _settle();
  }

  @override
  void didUpdateWidget(SupportingLayout oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.panel != null) _panel = widget.panel;
    if ((oldWidget.panel != null) == _open) return;
    if (!_motionEnabled) {
      _settle();
      return;
    }
    final target = _open ? 1.0 : 0.0;
    _effects.animateWith(
      SpringSimulation(
        Springs.expressiveDefaultEffects,
        _effects.value,
        target,
        _effects.velocity,
      ),
    );
    _spatial
        .animateWith(
          SpringSimulation(
            Springs.expressiveDefaultSpatial,
            _spatial.value,
            target,
            _spatial.velocity,
          ),
        )
        .whenCompleteOrCancel(() {
          if (mounted && !_open && !_spatial.isAnimating && _panel != null) {
            setState(() => _panel = null);
          }
        });
  }

  void _settle() {
    _spatial.value = _open ? 1 : 0;
    _effects.value = _open ? 1 : 0;
    _panel = widget.panel;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final wide =
          constraints.maxWidth >= 880 &&
          MediaQuery.textScalerOf(context).scale(14) < 22;
      final panelWidth = wide ? 360.0 : constraints.maxWidth;
      return AnimatedBuilder(
        animation: Listenable.merge([_spatial, _effects]),
        child: widget.child,
        builder: (context, child) {
          final spatial = _spatial.value;
          return ClipRect(
            child: Stack(
              fit: StackFit.expand,
              children: [
                PositionedDirectional(
                  start: 0,
                  top: 0,
                  bottom: 0,
                  end: wide
                      ? (376 * spatial).clamp(0, constraints.maxWidth)
                      : 0,
                  child: ExcludeFocus(
                    excluding: _open && !wide,
                    child: ExcludeSemantics(
                      excluding: _open && !wide,
                      child: IgnorePointer(
                        ignoring: _open && !wide,
                        child: Visibility(
                          visible: wide || !_open || _effects.value < 0.999,
                          maintainState: true,
                          child: child!,
                        ),
                      ),
                    ),
                  ),
                ),
                if (_panel != null)
                  PositionedDirectional(
                    top: 0,
                    bottom: 0,
                    end: (spatial - 1) * panelWidth,
                    width: panelWidth,
                    child: IgnorePointer(
                      ignoring: !_open,
                      child: ExcludeFocus(
                        excluding: !_open,
                        child: ExcludeSemantics(
                          excluding: !_open,
                          child: Opacity(
                            opacity: _effects.value.clamp(0, 1),
                            child: _panel,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      );
    },
  );

  @override
  void dispose() {
    _spatial.dispose();
    _effects.dispose();
    super.dispose();
  }
}
