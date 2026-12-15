import 'package:flutter/physics.dart';
import 'package:material_ui/material_ui.dart';

class SupportingLayout extends StatefulWidget {
  const SupportingLayout({
    required this.child,
    this.panel,
    this.minimumContentWidth = 504,
    this.breakpointConstraints,
    this.onDismissOverlay,
    super.key,
  }) : assert(minimumContentWidth >= 0);
  final Widget child;
  final Widget? panel;
  final double minimumContentWidth;

  /// Normal width bounds for responsive decisions during parent overshoot.
  final BoxConstraints? breakpointConstraints;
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
  late final _layoutSpatial = AnimationController.unbounded(vsync: this);
  late final _layoutEffects = AnimationController.unbounded(vsync: this);
  late final _layoutMotion = Listenable.merge([
    _motion,
    _layoutSpatial,
    _layoutEffects,
  ]);
  final _overlay = OverlayPortalController()..show();
  final _panelFocus = FocusScopeNode();
  late Widget? _panel = widget.panel;
  bool? _wide;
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
    _scheduleModalFocus();
  }

  @override
  void didUpdateWidget(SupportingLayout oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.panel != null) _panel = widget.panel;
    if ((oldWidget.panel != null) == _open) return;
    if (_open) _scheduleModalFocus();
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
        snapToEnd: true,
      ),
    );
    _spatial
        .animateWith(
          SpringSimulation(
            Springs.expressiveDefaultSpatial,
            _spatial.value,
            target,
            _spatial.velocity,
            snapToEnd: true,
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
    _layoutSpatial.value = _wide == true ? 1 : 0;
    _layoutEffects.value = _layoutSpatial.value;
    _panel = widget.panel;
  }

  void _updateLayout(bool wide) {
    if (_wide == wide) return;
    final initial = _wide == null;
    _wide = wide;
    _panelFocus.traversalEdgeBehavior = wide
        ? TraversalEdgeBehavior.parentScope
        : TraversalEdgeBehavior.closedLoop;
    if (initial) {
      _layoutSpatial.value = wide ? 1 : 0;
      _layoutEffects.value = _layoutSpatial.value;
    }
    // LayoutBuilder runs during layout; start transitions after that frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _wide != wide) return;
      if (!initial) {
        final target = wide ? 1.0 : 0.0;
        if (!_motionEnabled || _panel == null) {
          _layoutSpatial.value = target;
          _layoutEffects.value = target;
        } else {
          _layoutSpatial.animateWith(
            SpringSimulation(
              Springs.expressiveDefaultSpatial,
              _layoutSpatial.value,
              target,
              _layoutSpatial.velocity,
              snapToEnd: true,
            ),
          );
          _layoutEffects.animateWith(
            SpringSimulation(
              Springs.expressiveDefaultEffects,
              _layoutEffects.value,
              target,
              _layoutEffects.velocity,
              snapToEnd: true,
            ),
          );
        }
      }
      _focusModalPanel();
    });
  }

  void _scheduleModalFocus() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusModalPanel();
    });
  }

  void _focusModalPanel() {
    if (_open &&
        _wide == false &&
        !_panelFocus.hasFocus &&
        _panelFocus.canRequestFocus &&
        ModalRoute.of(context)?.isCurrent != false) {
      _panelFocus.requestFocus();
    }
  }

  Widget _panelView() => IgnorePointer(
    ignoring: !_open,
    child: ExcludeFocus(
      excluding: !_open,
      child: ExcludeSemantics(
        excluding: !_open,
        child: FocusScope(node: _panelFocus, child: _panel!),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final breakpointWidth =
          widget.breakpointConstraints?.constrainWidth(constraints.maxWidth) ??
          constraints.maxWidth;
      final wide =
          breakpointWidth >= widget.minimumContentWidth + 376 &&
          MediaQuery.textScalerOf(context).scale(14) < 22;
      _updateLayout(wide);
      final modal = _open && !wide;
      // A window can shrink before the side panel has finished sliding over it.
      final availableInset = (constraints.maxWidth - widget.minimumContentWidth)
          .clamp(0.0, double.infinity);
      final panelWidth = constraints.maxWidth.clamp(0.0, 360.0);
      return Semantics(
        container: true,
        child: OverlayPortal.overlayChildLayoutBuilder(
          controller: _overlay,
          overlayChildBuilder: (context, info) {
            final bounds = MatrixUtils.transformRect(
              info.childPaintTransform,
              Offset.zero & info.childSize,
            );
            return AnimatedBuilder(
              animation: _layoutMotion,
              builder: (context, _) {
                if (_panel == null) return const SizedBox.shrink();
                final exitDistance =
                    info.overlaySize.width - bounds.right + panelWidth;
                final offset = (1 - _spatial.value) * exitDistance;
                final scrim =
                    _effects.value.clamp(0.0, 1.0) *
                    (1 - _layoutEffects.value).clamp(0.0, 1.0);
                // The portal anchor is painted earlier; its barrier must not
                // remove that anchor and consequently its own semantic subtree.
                return Semantics(
                  container: true,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: IgnorePointer(
                          ignoring: !modal,
                          child: ExcludeSemantics(
                            excluding: !modal,
                            child: ModalBarrier(
                              color: Theme.of(context).colorScheme.scrim
                                  .withValues(alpha: .32 * scrim),
                              dismissible: modal,
                              onDismiss: widget.onDismissOverlay,
                              semanticsLabel: MaterialLocalizations.of(context)
                                  .modalBarrierDismissLabel,
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        top: bounds.top,
                        left: bounds.right - panelWidth + offset,
                        width: panelWidth,
                        height: bounds.height,
                        child: _panelView(),
                      ),
                    ],
                  ),
                );
              },
            );
          },
          child: AnimatedBuilder(
            animation: _layoutMotion,
            child: widget.child,
            builder: (context, child) => Padding(
              padding: EdgeInsets.only(
                right:
                    (availableInset.clamp(0.0, 376.0) *
                            _spatial.value *
                            _layoutSpatial.value)
                        .clamp(0.0, availableInset),
              ),
              child: ExcludeFocus(
                excluding: modal,
                child: ExcludeSemantics(
                  excluding: modal,
                  child: IgnorePointer(
                    ignoring: modal,
                    child: ClipRect(child: child),
                  ),
                ),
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
    _layoutSpatial.dispose();
    _layoutEffects.dispose();
    _panelFocus.dispose();
    super.dispose();
  }
}
