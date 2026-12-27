import 'dart:math' as math;

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/presentation/afterglow.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/library_browse.dart';
import '../library_labels.dart';
import '../motion/browse_motion.dart';
import 'collection_artwork.dart';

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
  double _drag = 0;
  bool _hover = false;
  bool _focus = false;
  bool _reduced = false;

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
    if (_reduced) _turn.value = 1;
    _syncSpin();
  }

  @override
  void didUpdateWidget(RecordArtwork oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.album.key != widget.album.key) {
      _drag = 0;
      if (!_reduced) _turn.forward(from: 0);
    }
    _syncSpin();
  }

  @override
  void dispose() {
    _spin.dispose();
    _turn.dispose();
    super.dispose();
  }

  void _release(double velocity) {
    final turn = _drag.abs() > 32 || velocity.abs() > 380;
    final direction = (velocity.abs() > 380 ? velocity : _drag).isNegative
        ? 1
        : -1;
    setState(() => _drag = 0);
    if (turn) widget.onTurn?.call(direction);
  }

  @override
  Widget build(BuildContext context) {
    final ink = widget.tone.ink;
    final lifted = _hover || _focus;
    final title = groupName(AppLocalizations.of(context), widget.album);
    return LayoutBuilder(
      builder: (context, box) {
        final width = math.min(box.maxWidth * .90, box.maxHeight * 1.31);
        final sleeve = width * .64;
        final disc = width * .625;
        final radius = (sleeve * .054).clamp(3.0, 18.0);
        final cover = CollectionArtwork(
          path: widget.album.artwork,
          radius: radius,
          cacheWidth: 512,
          placeholder: Symbols.album_rounded,
        );
        final jacket = DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            boxShadow: const [
              BoxShadow(
                color: Color(0x50220d2f),
                blurRadius: 17,
                spreadRadius: -5,
                offset: Offset(0, 11),
              ),
              BoxShadow(
                color: Color(0x3921102d),
                blurRadius: 2,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(color: const Color(0x38ffffff)),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment(.2, .4),
                colors: [Color(0x24ffffff), Color(0x00ffffff)],
              ),
            ),
            child: widget.heroTag == null
                ? cover
                : Hero(
                    tag: widget.heroTag!,
                    curve: Curves.easeInOutCubicEmphasized,
                    child: cover,
                  ),
          ),
        );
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
                        child: RepaintBoundary(
                          child: CollectionArtwork(
                            path: widget.album.artwork,
                            radius: 0,
                            placeholder: Symbols.album_rounded,
                            cacheWidth: 128,
                          ),
                        ),
                      ),
                      Center(
                        child: Container(
                          width: disc * .046,
                          height: disc * .046,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: widget.tone.surface(context),
                            border: Border.all(
                              color: Colors.black54,
                              width: 1.5,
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
        return GestureDetector(
          key: const ValueKey('record-sleeve'),
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onHorizontalDragUpdate: widget.onTurn == null
              ? null
              : (details) => setState(
                  () => _drag = (_drag + details.delta.dx).clamp(-64.0, 64.0),
                ),
          onHorizontalDragCancel: widget.onTurn == null
              ? null
              : () => setState(() => _drag = 0),
          onHorizontalDragEnd: widget.onTurn == null
              ? null
              : (details) => _release(details.velocity.pixelsPerSecond.dx),
          child: Stack(
            fit: StackFit.expand,
            children: [
              RepaintBoundary(
                child: CustomPaint(
                  painter: _RecordPrint(
                    widget.tone,
                    widget.tone.surface(context),
                  ),
                ),
              ),
              Center(
                child: TweenAnimationBuilder<double>(
                  duration: _reduced ? Duration.zero : Durations.medium2,
                  tween: Tween(end: lifted ? 1.0 : 0.0),
                  curve: Easing.emphasizedDecelerate,
                  builder: (context, pull, _) => AnimatedBuilder(
                    animation: _turn,
                    builder: (context, _) {
                      final enter =
                          1 - Curves.easeOutBack.transform(_turn.value);
                      return Transform.translate(
                        offset: Offset(_reduced ? 0 : _drag * .38, 0),
                        child: SizedBox(
                          width: width,
                          height: sleeve * 1.1,
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Positioned(
                                left: width * (.35 + .037 * pull - enter * .20),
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
                                child: Transform.rotate(
                                  angle: -.122 + .07 * pull + .07 * enter,
                                  child: jacket,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              Material(
                type: MaterialType.transparency,
                child: MouseRegion(
                  onEnter: (_) => setState(() => _hover = true),
                  onExit: (_) => setState(() => _hover = false),
                  child: Semantics(
                    label: widget.onOpen == null ? null : title,
                    child: InkWell(
                      onTap: widget.onOpen,
                      onFocusChange: (value) => setState(() => _focus = value),
                      focusColor: ink.withValues(alpha: .09),
                      hoverColor: Colors.transparent,
                      borderRadius: BorderRadius.circular(20),
                      mouseCursor: widget.onTurn == null
                          ? null
                          : _drag == 0
                          ? SystemMouseCursors.grab
                          : SystemMouseCursors.grabbing,
                    ),
                  ),
                ),
              ),
            ],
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
    brush.style = PaintingStyle.fill;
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
