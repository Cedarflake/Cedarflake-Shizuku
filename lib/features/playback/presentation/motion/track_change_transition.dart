import 'package:material_ui/material_ui.dart';

class TrackChangeTransition extends StatelessWidget {
  const TrackChangeTransition({
    required this.identity,
    required this.child,
    super.key,
  });

  final Object? identity;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration:
        MediaQuery.disableAnimationsOf(context) ||
            MediaQuery.reduceMotionOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 300),
    switchInCurve: Curves.easeInOut,
    switchOutCurve: Curves.easeInOut,
    layoutBuilder: (current, previous) => Stack(
      alignment: AlignmentDirectional.centerStart,
      children: [
        for (final outgoing in previous)
          Positioned.fill(
            child: IgnorePointer(
              child: ExcludeFocus(
                child: ExcludeSemantics(
                  child: OverflowBox(
                    alignment: AlignmentDirectional.topStart,
                    minHeight: 0,
                    maxHeight: double.infinity,
                    child: outgoing,
                  ),
                ),
              ),
            ),
          ),
        ?current,
      ],
    ),
    child: KeyedSubtree(key: ValueKey(identity), child: child),
  );
}

/// A cover stays opaque when interrupted. AnimatedSwitcher reverses a partial
/// fade-in and can retire the last opaque image before the replacement arrives.
class ArtworkTransition extends StatefulWidget {
  const ArtworkTransition({
    required this.image,
    required this.waiting,
    required this.fallback,
    super.key,
  });

  final ImageProvider? image;
  final bool waiting;
  final Widget fallback;

  @override
  State<ArtworkTransition> createState() => _ArtworkTransitionState();
}

class _ArtworkTransitionState extends State<ArtworkTransition>
    with SingleTickerProviderStateMixin {
  late final _blend = AnimationController(
    vsync: this,
    duration: Durations.medium2,
  )..addStatusListener(_settled);
  late final _opacity = _blend.drive(CurveTween(curve: Curves.easeInOut));
  late ImageProvider? _base = widget.image;
  late ImageProvider? _top = _base;
  bool _settling = false;
  bool _reduced = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.reduceMotionOf(context);
    if (_reduced) _snap();
  }

  void _snap() {
    if (!widget.waiting) {
      _base = widget.image;
    } else if (_blend.value >= .5) {
      _base = _top;
    }
    _top = _base;
    _settling = false;
    _blend.reset();
  }

  @override
  void didUpdateWidget(ArtworkTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.image == widget.image &&
        oldWidget.waiting == widget.waiting) {
      return;
    }
    if (_reduced) {
      _snap();
    } else if (widget.waiting) {
      // A later decode supersedes any image that has not become visible.
      if (_blend.value == 0) _snap();
    } else if (_base == _top) {
      _start();
    } else if (widget.image == _base || widget.image == _top) {
      _settling = false;
      if (widget.image == _base) {
        _blend.reverse();
      } else {
        _blend.forward();
      }
    } else if (!_settling) {
      // Finish toward the nearer endpoint, then blend in the latest request.
      // A burst cannot extend this handoff or accumulate outgoing layers.
      _settling = true;
      if (_blend.value < .5) {
        _blend.animateBack(0, duration: Durations.short1);
      } else {
        _blend.animateTo(1, duration: Durations.short1);
      }
    }
  }

  void _start() {
    _settling = false;
    _blend.reset();
    if (widget.waiting) return;
    _top = widget.image;
    if (_top != _base) _blend.forward();
  }

  void _settled(AnimationStatus status) {
    if (status.isAnimating || _base == _top) return;
    setState(() {
      if (status == AnimationStatus.completed) _base = _top;
      _top = _base;
      _start();
    });
  }

  @override
  void dispose() {
    _blend.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget layer(ImageProvider? image, Animation<double> opacity) =>
        FadeTransition(
          key: ValueKey(image),
          opacity: opacity,
          child: image == null
              ? widget.fallback
              : Image(
                  image: image,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => widget.fallback,
                ),
        );

    return Stack(
      fit: StackFit.expand,
      children: [
        layer(_base, kAlwaysCompleteAnimation),
        if (_top != _base) layer(_top, _opacity),
        // Subscribe before the loader releases the pending decoded frame.
        if (_settling && !widget.waiting)
          layer(widget.image, kAlwaysDismissedAnimation),
      ],
    );
  }
}
