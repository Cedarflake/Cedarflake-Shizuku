import 'dart:async';
import 'dart:math' as math;

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/presentation/afterglow.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../playback/presentation/widgets/track_artwork.dart';
import '../../domain/library_browse.dart';
import '../library_labels.dart';
import '../motion/browse_motion.dart';
import '../motion/collection_route.dart';
import 'collection_artwork.dart';
import 'collection_tile.dart';

/// The card and its artwork use the same paper color for every animation frame.
class RecordPaper extends InheritedWidget {
  const RecordPaper({required this.color, required super.child, super.key});

  final Color color;

  static Color of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<RecordPaper>()!.color;

  @override
  bool updateShouldNotify(RecordPaper oldWidget) => color != oldWidget.color;
}

/// The gesture is confined to the sleeve. The rest of the panel keeps its
/// normal focus traversal, including when the record is turned rapidly.
class RecordArtwork extends StatefulWidget {
  const RecordArtwork({
    required this.album,
    required this.tone,
    required this.playing,
    required this.onTurn,
    this.onOpen,
    this.heroTag,
    super.key,
  });

  final LibraryGroup album;
  final AfterglowTone tone;
  final bool playing;
  final ValueChanged<int>? onTurn;
  final VoidCallback? onOpen;
  final Object? heroTag;

  @override
  State<RecordArtwork> createState() => _RecordArtworkState();
}

class _RecordArtworkState extends State<RecordArtwork>
    with TickerProviderStateMixin {
  late final _spin = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 12),
  );
  late final _turn = AnimationController(
    vsync: this,
    value: 1,
    duration: Durations.long2,
  );
  late final _drag = AnimationController.unbounded(vsync: this);
  late final _lift = AnimationController(
    vsync: this,
    duration: Durations.medium2,
  );
  late final _motion = Listenable.merge([_turn, _drag, _lift]);
  late double _sleeveRadius;
  late String? _coverPath = widget.album.artwork;
  Timer? _coverTimer;
  double _startDepth = 0;
  double? _dragDistance;
  bool _hover = false;
  bool _focus = false;
  bool _reduced = false;

  double get _pull => Curves.easeInOut.transform(_lift.value);
  double get _angle => -.122 + .07 * (_pull + _depth);

  void _updateLift({bool? hover, bool? focus}) {
    _hover = hover ?? _hover;
    _focus = focus ?? _focus;
    final raised = _hover || _focus;
    if (_reduced) {
      _lift.value = raised ? 1 : 0;
    } else if (raised) {
      _lift.forward();
    } else {
      _lift.reverse();
    }
  }

  // The disc tucks behind the sleeve before springing back. A new turn
  // starts at the depth already on screen, including during the rebound.
  double get _depth {
    final t = _turn.value;
    const tuck = .34;
    if (t < tuck) {
      return _startDepth +
          (1 - _startDepth) * Curves.easeInOut.transform(t / tuck);
    }
    return 1 - Curves.easeOutBack.transform((t - tuck) / (1 - tuck));
  }

  void _syncSpin() {
    if (widget.playing && !_reduced && TickerMode.valuesOf(context).enabled) {
      if (!_spin.isAnimating) _spin.repeat();
    } else {
      _spin.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = reduceBrowseMotion(context);
    if (_reduced) {
      _coverTimer?.cancel();
      _coverTimer = null;
      _coverPath = widget.album.artwork;
      _turn.value = 1;
      if (_dragDistance == null) _drag.value = 0;
      _updateLift();
    }
    _syncSpin();
  }

  @override
  void didUpdateWidget(RecordArtwork oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_dragDistance != null &&
        (widget.onTurn == null || oldWidget.album.key != widget.album.key)) {
      _settle();
    }
    final turned = oldWidget.album.key != widget.album.key;
    if (!_reduced && turned) {
      _startDepth = _depth;
      _turn.forward(from: 0);
    }
    if (turned || oldWidget.album.artwork != widget.album.artwork) {
      final waiting = _coverTimer?.isActive ?? false;
      _coverTimer?.cancel();
      _coverTimer = null;
      final target = widget.album.artwork;
      if (_reduced || (!turned && !waiting)) {
        _coverPath = target;
      } else if (_coverPath != target) {
        // Page and turn feedback stay immediate. Avoid handing every skipped
        // record (including missing artwork) to the crossfade during a burst.
        _coverTimer = Timer(const Duration(milliseconds: 260), () {
          _coverTimer = null;
          if (mounted) setState(() => _coverPath = target);
        });
      }
    }
    _syncSpin();
  }

  @override
  void dispose() {
    _coverTimer?.cancel();
    _spin.dispose();
    _turn.dispose();
    _drag.dispose();
    _lift.dispose();
    super.dispose();
  }

  void _settle() {
    if (_dragDistance == null) return;
    setState(() => _dragDistance = null);
    if (_reduced) {
      _drag.value = 0;
    } else if (_drag.value != 0) {
      _drag.animateTo(
        0,
        duration: Durations.medium1,
        curve: Easing.standardDecelerate,
      );
    }
  }

  void _release(double velocity) {
    final distance = _dragDistance;
    if (distance == null) return;
    _settle();
    if (distance.abs() <= 32 && velocity.abs() <= 380) return;
    final direction = velocity.abs() > 380 ? velocity : distance;
    widget.onTurn?.call(direction.isNegative ? 1 : -1);
  }

  Widget _jacket(Widget cover, double radius, {double lift = 1}) {
    final corners = BorderRadius.circular(radius);
    Color tint(Color color) => Color.lerp(null, color, lift)!;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: corners,
        boxShadow: [
          BoxShadow(
            color: tint(const Color(0x50220d2f)),
            blurRadius: 17,
            spreadRadius: -5,
            offset: Offset(0, 11 * lift),
          ),
          BoxShadow(
            color: tint(const Color(0x3921102d)),
            blurRadius: 2,
            offset: Offset(0, 2 * lift),
          ),
        ],
      ),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: corners,
          border: Border.all(color: tint(const Color(0x38ffffff))),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: const Alignment(.2, .4),
            colors: [tint(const Color(0x24ffffff)), const Color(0x00ffffff)],
          ),
        ),
        child: cover,
      ),
    );
  }

  // Keep the flight bounds axis-aligned. Only the cover inside rotates.
  Widget _sleeve(Widget jacket) {
    final path = widget.album.artwork;
    return HeroMode(
      enabled: widget.heroTag != null,
      child: AlbumCoverHero(
        tag: widget.heroTag ?? widget.album.key,
        flightShuttleBuilder: (_, animation, _, _, _) => AnimatedBuilder(
          key: const ValueKey('album-cover-flight'),
          // The pointer can enter or leave the destination during the flight.
          // Both the shuttle and the resting jacket follow the same live tilt.
          animation: Listenable.merge([animation, _motion]),
          child: CollectionArtwork(
            path: path,
            placeholder: Symbols.album_rounded,
            radius: 0,
          ),
          builder: (_, child) {
            final t = animation.value;
            const start = CollectionTile.coverRadius;
            final corner = start + (_sleeveRadius - start) * t;
            return Transform.rotate(
              angle: _angle * t,
              child: _jacket(
                ClipRRect(
                  borderRadius: BorderRadius.circular(corner),
                  child: child,
                ),
                corner,
                lift: t,
              ),
            );
          },
        ),
        child: Transform.rotate(angle: _angle, child: jacket),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ink = widget.tone.ink;
    final paper = RecordPaper.of(context);
    final title = groupName(AppLocalizations.of(context), widget.album);
    return LayoutBuilder(
      builder: (context, box) {
        final width = math.min(box.maxWidth * .90, box.maxHeight * 1.31);
        final sleeve = width * .64;
        final disc = width * .625;
        _sleeveRadius = (sleeve * .054).clamp(3.0, 18.0);
        // Both surfaces subscribe to one decoded image and retain the
        // previous frame until its replacement is ready.
        Widget cover(double side, double corner) => TrackArtwork(
          path: _coverPath,
          size: side,
          cornerRadius: corner,
          decodeSize: 512 / MediaQuery.devicePixelRatioOf(context),
          placeholder: const CollectionArtwork(
            placeholder: Symbols.album_rounded,
            radius: 0,
          ),
        );
        final jacket = _jacket(cover(sleeve, _sleeveRadius), _sleeveRadius);
        final vinyl = RepaintBoundary(
          child: CustomPaint(
            painter: const RecordGrooves(),
            child: Center(
              child: SizedBox.square(
                dimension: disc * .38,
                child: ClipOval(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      RotationTransition(
                        turns: _spin,
                        child: RepaintBoundary(child: cover(disc * .38, 0)),
                      ),
                      Center(
                        child: AnimatedContainer(
                          duration: _reduced
                              ? Duration.zero
                              : Durations.medium2,
                          curve: Curves.easeInOut,
                          width: disc * .046,
                          height: disc * .046,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: paper,
                              border: Border.all(
                                color: Colors.black54,
                                width: 1.5,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        return Listener(
          // An accepted horizontal drag also reports End on pointer cancel.
          // Release the sleeve before the gesture recognizer can turn it.
          onPointerCancel: (_) => _settle(),
          child: GestureDetector(
            key: const ValueKey('record-sleeve'),
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onHorizontalDragStart: widget.onTurn == null
                ? null
                : (_) {
                    _drag.stop();
                    setState(() => _dragDistance = 0);
                  },
            onHorizontalDragUpdate: widget.onTurn == null
                ? null
                : (details) {
                    final distance = _dragDistance;
                    if (distance == null) return;
                    final delta = details.delta.dx;
                    _dragDistance = (distance + delta).clamp(-64.0, 64.0);
                    _drag.value = (_drag.value + delta).clamp(-64.0, 64.0);
                  },
            onHorizontalDragCancel: widget.onTurn == null ? null : _settle,
            onHorizontalDragEnd: widget.onTurn == null
                ? null
                : (details) => _release(details.velocity.pixelsPerSecond.dx),
            child: Stack(
              fit: StackFit.expand,
              children: [
                RepaintBoundary(
                  child: CustomPaint(painter: _RecordPrint(widget.tone, paper)),
                ),
                Center(
                  child: AnimatedBuilder(
                    animation: _motion,
                    builder: (context, _) {
                      final pull = _pull;
                      final depth = _depth;
                      return Transform.translate(
                        offset: Offset(_reduced ? 0 : _drag.value * .38, 0),
                        child: SizedBox(
                          width: width,
                          height: sleeve * 1.1,
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Positioned(
                                left: width * (.35 + .037 * pull - depth * .14),
                                top: sleeve * .065,
                                width: disc,
                                height: disc,
                                child: Transform.rotate(
                                  angle: .62 * pull,
                                  child: vinyl,
                                ),
                              ),
                              Positioned(
                                left: width * (.04 - .012 * pull),
                                top: sleeve * .05,
                                width: sleeve,
                                height: sleeve,
                                child: _sleeve(jacket),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                Material(
                  type: MaterialType.transparency,
                  child: MouseRegion(
                    onEnter: (_) => _updateLift(hover: true),
                    onExit: (_) => _updateLift(hover: false),
                    child: Semantics(
                      label: widget.onOpen == null ? null : title,
                      child: InkWell(
                        onTap: widget.onOpen,
                        onFocusChange: (value) => _updateLift(focus: value),
                        focusColor: ink.withValues(alpha: .09),
                        hoverColor: Colors.transparent,
                        borderRadius: BorderRadius.circular(20),
                        mouseCursor: widget.onTurn == null
                            ? null
                            : _dragDistance != null
                            ? SystemMouseCursors.grabbing
                            : SystemMouseCursors.grab,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _RecordPrint extends CustomPainter {
  const _RecordPrint(this.tone, this.stock);
  final Color stock;
  final AfterglowTone tone;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(size.width / 350, size.height / 256);
    final brush = Paint()..color = tone.accent.withValues(alpha: .13);
    canvas.drawPath(
      Path()
        ..moveTo(-12, 196)
        ..quadraticBezierTo(94, 168, 129, 96)
        ..cubicTo(170, 11, 267, 62, 386, 8)
        ..lineTo(386, 270)
        ..lineTo(-12, 270)
        ..close(),
      brush,
    );
    brush
      ..style = PaintingStyle.stroke
      ..strokeWidth = .95
      ..color = tone.accent.withValues(alpha: .30);
    for (var i = 0; i < 8; i++) {
      canvas.drawCircle(const Offset(192, 153), 116.0 + i * 8, brush);
    }
    // Taper the print into the paper at the edges of the artwork area.
    brush
      ..style = PaintingStyle.fill
      ..color = stock;
    const rect = Rect.fromLTWH(0, 0, 350, 256);
    final paper = stock;
    for (final axis in [Alignment.topCenter, Alignment.centerLeft]) {
      brush.shader = LinearGradient(
        begin: axis,
        end: -axis,
        colors: [
          paper,
          paper.withValues(alpha: 0),
          paper.withValues(alpha: 0),
          paper,
        ],
        stops: axis == Alignment.topCenter
            ? const [0, .16, .77, 1]
            : const [0, .08, .9, 1],
      ).createShader(rect);
      canvas.drawRect(rect, brush);
    }
    brush.shader = null;
    for (final (x, y, scale, ink) in [
      (34.0, 57.0, .75, tone.accent),
      (52.0, 37.0, .34, tone.ink),
      (320.0, 169.0, .48, tone.ink),
      (302.0, 192.0, .83, const Color(0xfffffad4)),
    ]) {
      paintGlint(canvas, Offset(x, y), 19 * scale, ink);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RecordPrint oldDelegate) =>
      tone != oldDelegate.tone || stock != oldDelegate.stock;
}
