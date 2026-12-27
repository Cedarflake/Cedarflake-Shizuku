import 'package:flutter/rendering.dart' show OverflowBoxFit;
import 'package:material_ui/material_ui.dart';

bool reduceBrowseMotion(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context) ||
    MediaQuery.reduceMotionOf(context);

/// For small, independent pieces of content. Departing controls are paint only.
class BrowseSwap extends StatelessWidget {
  const BrowseSwap({
    required this.child,
    required this.identity,
    this.duration = Durations.short3,
    this.resize = false,
    this.clipBehavior = Clip.hardEdge,
    this.slideTabs = false,
    this.alignment = AlignmentDirectional.topStart,
    super.key,
  });

  final Widget child;
  final Object identity;
  final Duration duration;
  final bool resize;
  final Clip clipBehavior;
  final bool slideTabs;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    if (reduceBrowseMotion(context)) return child;
    final reflow = resize && !slideTabs;
    final content = AnimatedSwitcher(
      duration: duration,
      switchInCurve: reflow
          ? const Interval(.3, 1, curve: Easing.standardDecelerate)
          : Easing.standard,
      switchOutCurve: reflow
          ? Interval(.7, 1, curve: Easing.standardAccelerate.flipped)
          : Easing.standard.flipped,
      transitionBuilder: slideTabs
          ? _slide
          : AnimatedSwitcher.defaultTransitionBuilder,
      layoutBuilder: (current, previous) => Stack(
        alignment: alignment,
        clipBehavior: clipBehavior,
        children: [
          // A resize can cross the same breakpoint repeatedly before settling.
          if (previous.lastOrNull case final outgoing?)
            _layer(outgoing, outgoing: true),
          if (current != null) _layer(current, outgoing: false),
        ],
      ),
      child: KeyedSubtree(key: ValueKey<Object>(identity), child: child),
    );
    if (!resize) return content;
    return AnimatedSize(
      duration: duration,
      curve: Easing.standard,
      alignment: alignment,
      // A tight rectangular clip cuts into button edges at fractional offsets.
      clipBehavior: clipBehavior,
      child: clipBehavior == Clip.none
          ? content
          : ClipRect(clipBehavior: clipBehavior, child: content),
    );
  }

  // Keep the switcher's key and element path when a section starts leaving.
  // Only the incoming layer contributes to the size of the stack.
  Widget _layer(Widget transition, {required bool outgoing}) {
    if (!resize && !outgoing) return transition;
    final inset = outgoing ? 0.0 : null;
    return Positioned(
      key: transition.key,
      top: inset,
      bottom: inset,
      left: inset,
      right: inset,
      child: IgnorePointer(
        ignoring: outgoing,
        child: ExcludeFocus(
          excluding: outgoing,
          child: ExcludeSemantics(
            excluding: outgoing,
            child: HeroMode(
              enabled: !outgoing,
              child: resize
                  ? OverflowBox(
                      alignment: alignment,
                      fit: OverflowBoxFit.deferToChild,
                      minWidth: inset,
                      maxWidth: outgoing && !slideTabs ? double.infinity : null,
                      minHeight: inset,
                      maxHeight: outgoing ? double.infinity : null,
                      child: transition,
                    )
                  : Align(alignment: alignment, child: transition),
            ),
          ),
        ),
      ),
    );
  }

  static Widget _slide(Widget child, Animation<double> animation) =>
      SlideTransition(
        position: Tween<Offset>(
          begin: Offset(child.key == const ValueKey<Object>(true) ? 1 : -1, 0),
          end: Offset.zero,
        ).animate(animation),
        child: child,
      );
}

/// The tab controls and the lists own their scroll positions. An outer PageView
/// would also respond to ensureVisible on a button near the right edge, moving
/// to a neighboring page without changing the active query.
class BrowsePanes extends StatefulWidget {
  const BrowsePanes({required this.index, required this.child, super.key});
  final int index;
  final Widget child;

  @override
  State<BrowsePanes> createState() => _BrowsePanesState();
}

class _BrowsePanesState extends State<BrowsePanes>
    with SingleTickerProviderStateMixin {
  late final _motion =
      AnimationController(vsync: this, duration: Durations.medium2, value: 1)
        ..addStatusListener((status) {
          if (status == AnimationStatus.completed && _previous != null) {
            setState(() => _previous = null);
          }
        });
  final _enter = Tween<Offset>(begin: Offset.zero, end: Offset.zero);
  final _exit = Tween<Offset>(begin: Offset.zero, end: Offset.zero);
  late final _curve = _motion.drive(CurveTween(curve: Easing.standard));
  BrowsePanes? _previous;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceBrowseMotion(context)) _motion.value = 1;
  }

  @override
  void didUpdateWidget(BrowsePanes oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.index == oldWidget.index || reduceBrowseMotion(context)) return;
    final direction = Offset(widget.index > oldWidget.index ? 1 : -1, 0);
    final start = _previous?.index == widget.index
        ? _exit.evaluate(_curve)
        : direction;
    final outgoing = _enter.evaluate(_curve);
    _enter.begin = start;
    _exit.begin = outgoing;
    _exit.end = -direction;
    _previous = oldWidget;
    _motion.forward(from: 0);
  }

  Widget _pane(BrowsePanes page, {required bool active}) => SlideTransition(
    key: ValueKey(page.index),
    position: _curve.drive(active ? _enter : _exit),
    textDirection: Directionality.of(context),
    child: ExcludeFocus(
      excluding: !active,
      child: IgnorePointer(
        ignoring: !active,
        child: ExcludeSemantics(
          excluding: !active,
          child: HeroMode(enabled: active, child: page.child),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => ClipRect(
    child: Stack(
      fit: StackFit.expand,
      children: [
        if (_previous case final previous?) _pane(previous, active: false),
        _pane(widget, active: true),
      ],
    ),
  );

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }
}

/// Keep a single live list and locator, including when a query completes late.
class BrowseTransition extends StatefulWidget {
  const BrowseTransition({
    required this.child,
    required this.location,
    required this.depth,
    this.search,
    this.loading = false,
    super.key,
  });

  final Widget child;
  final Object? location;
  final int depth;
  final Object? search;
  final bool loading;

  @override
  State<BrowseTransition> createState() => _BrowseTransitionState();
}

class _BrowseTransitionState extends State<BrowseTransition>
    with SingleTickerProviderStateMixin {
  late final _motion = AnimationController(vsync: this, value: 1);
  late final _fade = _motion.drive(
    CurveTween(curve: Easing.standardDecelerate),
  );
  late final _distance = Tween<Offset>(begin: Offset.zero, end: Offset.zero);
  late final _position = _motion
      .drive(CurveTween(curve: Easing.standard))
      .drive(_distance);
  BrowseTransition? _displayed;

  @override
  void initState() {
    super.initState();
    if (widget.search != null && !widget.loading) {
      _motion.duration = Durations.short3;
      _motion.forward(from: 0);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceBrowseMotion(context)) _motion.value = 1;
  }

  @override
  void didUpdateWidget(BrowseTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.loading || reduceBrowseMotion(context)) return;
    final previous = _displayed ?? oldWidget;
    final searchChanged = previous.search != widget.search;
    final moved = previous.location != widget.location;
    if (!searchChanged && !moved && !previous.loading) return;

    final direction = widget.depth < previous.depth ? -1.0 : 1.0;
    _distance.begin = moved && !searchChanged
        ? Offset(.05 * direction, 0)
        : Offset.zero;
    _motion.duration = searchChanged || !moved
        ? Durations.short3
        : Durations.medium2;
    _motion.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.loading) _displayed = widget;
    final waiting = widget.loading && _displayed != null;
    return ClipRect(
      child: IgnorePointer(
        ignoring: waiting,
        child: ExcludeFocus(
          excluding: waiting,
          child: SlideTransition(
            position: _position,
            textDirection: Directionality.of(context),
            child: FadeTransition(
              opacity: _fade,
              child: waiting ? _displayed!.child : widget.child,
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }
}
