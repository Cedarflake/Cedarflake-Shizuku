import 'package:flutter/physics.dart';
import 'package:material_ui/material_ui.dart';

class SupportingLayout extends StatefulWidget {
  const SupportingLayout({
    required this.child,
    this.panel,
    this.minimumContentWidth = 504,
    this.onDismissOverlay,
    super.key,
  }) : assert(minimumContentWidth >= 0);
  final Widget child;
  final Widget? panel;
  final double minimumContentWidth;
  final VoidCallback? onDismissOverlay;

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
  late final _motion = Listenable.merge([_spatial, _effects]);
  final _overlay = OverlayPortalController()..show();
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

  Widget _panelView({bool modal = false}) => IgnorePointer(
    ignoring: !_open,
    child: ExcludeFocus(
      excluding: !_open,
      child: ExcludeSemantics(
        excluding: !_open,
        child: Opacity(
          opacity: _effects.value.clamp(0, 1),
          child: modal ? FocusScope(autofocus: true, child: _panel!) : _panel,
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final wide =
          constraints.maxWidth >= widget.minimumContentWidth + 376 &&
          MediaQuery.textScalerOf(context).scale(14) < 22;
      final modal = !wide && widget.onDismissOverlay != null;
      final panelWidth = wide || modal
          ? constraints.maxWidth.clamp(0.0, 360.0)
          : constraints.maxWidth;
      final travel = (constraints.maxWidth - panelWidth).clamp(0.0, 16.0);
      double inset() => (1 - _spatial.value).clamp(0.0, 1.0) * travel;
      return Semantics(
        container: true,
        child: OverlayPortal.overlayChildLayoutBuilder(
          controller: _overlay,
          overlayChildBuilder: (context, info) {
            if (!modal) return const SizedBox.shrink();
            final bounds = MatrixUtils.transformRect(
              info.childPaintTransform,
              Offset.zero & info.childSize,
            );
            return AnimatedBuilder(
              animation: _motion,
              builder: (context, _) {
                if (_panel == null) return const SizedBox.shrink();
                return Stack(
                  children: [
                    Positioned.fill(
                      child: IgnorePointer(
                        ignoring: !_open,
                        child: ExcludeSemantics(
                          excluding: !_open,
                          child: ModalBarrier(
                            color: Theme.of(context).colorScheme.scrim
                                .withValues(
                                  alpha: .32 * _effects.value.clamp(0.0, 1.0),
                                ),
                            dismissible: _open,
                            onDismiss: widget.onDismissOverlay,
                            semanticsLabel: MaterialLocalizations.of(context)
                                .modalBarrierDismissLabel,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: bounds.top,
                      left: bounds.right - panelWidth - inset(),
                      width: panelWidth,
                      height: bounds.height,
                      child: _panelView(modal: true),
                    ),
                  ],
                );
              },
            );
          },
          child: AnimatedBuilder(
            animation: _motion,
            child: widget.child,
            builder: (context, child) => ClipRect(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  PositionedDirectional(
                    start: 0,
                    top: 0,
                    bottom: 0,
                    end: wide
                        ? (376 * _spatial.value).clamp(0, constraints.maxWidth)
                        : 0,
                    child: ExcludeFocus(
                      excluding: _open && !wide,
                      child: ExcludeSemantics(
                        excluding: _open && !wide,
                        child: IgnorePointer(
                          ignoring: _open && !wide,
                          child: Visibility(
                            visible:
                                wide ||
                                modal ||
                                !_open ||
                                _effects.value < .999,
                            maintainState: true,
                            child: child!,
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (_panel != null && !modal)
                    PositionedDirectional(
                      top: 0,
                      bottom: 0,
                      end: inset(),
                      width: panelWidth,
                      child: _panelView(),
                    ),
                ],
              ),
            ),
          ),
        ),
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
