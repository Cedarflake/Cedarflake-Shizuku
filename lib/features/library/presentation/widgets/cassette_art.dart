import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../app/presentation/afterglow.dart';

/// All layers share one coordinate space so the cover, lettering and moving
/// reels stay registered during the flight into the collapsing header.
class CassetteArt extends StatelessWidget {
  const CassetteArt({
    required this.tone,
    required this.duration,
    required this.turns,
    required this.lift,
    required this.focused,
    required this.face,
    super.key,
  });

  final AfterglowTone tone;
  final Duration duration;
  final Animation<double> turns;
  final double lift;
  final bool focused;
  final Widget face;

  static Widget buildHeroFlight(
    BuildContext context,
    Animation<double> animation,
    HeroFlightDirection direction,
    BuildContext fromContext,
    BuildContext toContext,
  ) {
    final from = (fromContext.widget as Hero).child as CassetteArt;
    final to = (toContext.widget as Hero).child as CassetteArt;
    final progress = direction == HeroFlightDirection.push
        ? animation
        : ReverseAnimation(animation);
    // Match the departing reel phase, then shed the shortest angular
    // difference while the destination's reels can keep spinning.
    final offset = from.turns.value - to.turns.value;
    final phase = offset - offset.round();
    final turns = Animation<double>.fromValueListenable(
      progress,
      transformer: (t) => to.turns.value + phase * (1 - t),
    );
    return AnimatedBuilder(
      animation: progress,
      child: from.face,
      builder: (context, face) {
        final target = toContext.mounted
            ? (toContext.widget as Hero).child as CassetteArt
            : to;
        return CassetteArt(
          tone: from.tone,
          duration: from.duration,
          turns: turns,
          lift: from.lift + (target.lift - from.lift) * progress.value,
          focused: false,
          face: face!,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final paper = tone.surface(context);
    final minutes = (duration.inMilliseconds / Duration.millisecondsPerMinute)
        .round();
    Widget mark(String text, {bool inverse = false}) => DecoratedBox(
      decoration: BoxDecoration(
        color: inverse ? tone.ink : paper,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
        child: Text(
          text,
          textScaler: TextScaler.noScaling,
          style: TextStyle(
            fontFamily: 'Consolas',
            fontWeight: FontWeight.w800,
            color: inverse ? paper : tone.ink,
            fontSize: 15,
            height: 1,
          ),
        ),
      ),
    );
    final shell = FittedBox(
      child: Container(
        width: 300,
        height: 300 / 1.8,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            if (lift > 0)
              BoxShadow(
                color: Color.lerp(null, const Color(0x291a071b), lift)!,
                blurRadius: 10,
                offset: Offset(0, 6 * lift),
              ),
          ],
        ),
        foregroundDecoration: focused
            ? BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: tone.ink, width: 4),
              )
            : null,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: CustomPaint(
            painter: _Shell(tone, paper),
            child: Stack(
              children: [
                Positioned(
                  left: 18,
                  right: 18,
                  top: 12,
                  height: 106,
                  child: ClipRRect(
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(12),
                    ),
                    child: DecoratedBox(
                      position: DecorationPosition.foreground,
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            Color(0x18ffffff),
                            Colors.transparent,
                            Color(0x0c11051a),
                          ],
                        ),
                      ),
                      child: face,
                    ),
                  ),
                ),
                Positioned(left: 26, top: 20, child: mark('A')),
                Positioned(
                  right: 26,
                  top: 20,
                  child: mark(
                    minutes.toString().padLeft(2, '0'),
                    inverse: true,
                  ),
                ),
                Positioned(
                  left: 63,
                  top: 48,
                  width: 174,
                  height: 53,
                  child: RepaintBoundary(
                    child: CustomPaint(painter: _Reels(turns, paper)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return Transform.rotate(
      angle: -1.4 * math.pi / 180 * lift,
      child: Transform.scale(scale: 1 - .014 * lift, child: shell),
    );
  }
}

class _Shell extends CustomPainter {
  const _Shell(this.tone, this.paper);
  final AfterglowTone tone;
  final Color paper;

  @override
  void paint(Canvas canvas, Size size) {
    final ink = tone.ink;
    final pen = Paint()..color = paper;
    final outer = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(16),
    );
    canvas.drawRRect(outer, pen);
    canvas.drawRRect(
      outer.shift(const Offset(0, -2)),
      pen
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = ink.withValues(alpha: .15),
    );

    final face = RRect.fromLTRBR(18, 12, 282, 132, const Radius.circular(12));
    canvas.save();
    canvas.clipRRect(face);
    canvas.drawRRect(
      face,
      pen
        ..style = PaintingStyle.fill
        ..color = Color.lerp(paper, tone.accent, .36)!,
    );
    pen
      ..color = tone.accent.withValues(alpha: .6)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4;
    for (var i = 0; i < 9; i++) {
      final y = 40.0 + i * 8;
      canvas.drawPath(
        Path()
          ..moveTo(6, y)
          ..quadraticBezierTo(67, y + 70, 142, y + 14)
          ..quadraticBezierTo(217, y - 42, 294, y + 10),
        pen,
      );
    }
    pen.style = PaintingStyle.fill;
    final stripes = [ink, const Color(0xfffff7bd), tone.accent];
    for (final (i, color) in stripes.indexed) {
      canvas.drawRect(
        Rect.fromLTWH(18, 117 + i * 5.0, 264, 5),
        pen..color = color,
      );
    }
    canvas.restore();

    canvas.save();
    canvas.translate(0, size.height - 44);
    final skirt = Path()
      ..moveTo(48, 44)
      ..lineTo(57, 7)
      ..quadraticBezierTo(58, 2, 64, 2)
      ..lineTo(236, 2)
      ..quadraticBezierTo(242, 2, 243, 7)
      ..lineTo(252, 44);
    canvas.drawPath(skirt, pen..color = ink.withValues(alpha: .17));
    canvas.drawPath(
      skirt,
      pen
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = Colors.white60,
    );
    pen.color = ink.withValues(alpha: .13);
    canvas.drawLine(const Offset(72, 12), const Offset(228, 12), pen);
    canvas.drawLine(const Offset(70, 17), const Offset(230, 17), pen);
    pen
      ..style = PaintingStyle.fill
      ..color = ink;
    for (final x in [76.0, 224.0]) {
      canvas.drawCircle(Offset(x, 31), 4.8, pen);
    }
    for (final x in [99.0, 189.0]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, 24, 12, 9),
          const Radius.circular(4),
        ),
        pen,
      );
    }
    canvas.restore();

    for (final x in [10.0, 290.0]) {
      for (final y in [14.0, size.height - 17]) {
        canvas.save();
        canvas.translate(x, y);
        canvas.rotate(.58);
        canvas.drawCircle(
          Offset.zero,
          4,
          pen..color = Color.lerp(paper, ink, .56)!,
        );
        pen
          ..color = paper
          ..strokeWidth = 1;
        canvas.drawLine(const Offset(-2.7, 0), const Offset(2.7, 0), pen);
        canvas.drawLine(const Offset(0, -2.7), const Offset(0, 2.7), pen);
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(_Shell oldDelegate) =>
      tone != oldDelegate.tone || paper != oldDelegate.paper;
}

class _Reels extends CustomPainter {
  _Reels(this.turns, this.paper) : super(repaint: turns);
  final Animation<double> turns;
  final Color paper;

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint();
    final frame = RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(1),
      const Radius.circular(26),
    );
    canvas.drawRRect(frame, pen..color = Colors.white60);
    canvas.drawRRect(frame.deflate(1.5), pen..color = const Color(0xff16141e));
    canvas.drawRRect(frame.deflate(3), pen..color = const Color(0xff41404b));
    canvas.drawRRect(frame.deflate(4.5), pen..color = const Color(0xff1e1b27));
    canvas.save();
    final window = RRect.fromLTRBR(53, 15, 121, 38, const Radius.circular(4));
    canvas.clipRRect(window);
    canvas.drawRRect(
      window,
      pen..color = Color.lerp(paper, const Color(0xff34313b), .36)!,
    );
    for (final x in [41.0, 140.0]) {
      canvas.drawCircle(
        Offset(x, 26.5),
        35,
        pen..color = const Color(0xff534442),
      );
    }
    pen
      ..strokeWidth = 1.4
      ..color = const Color(0xccffffff);
    for (var i = 0; i < 15; i++) {
      final x = 56 + 4.4 * i;
      canvas.drawLine(Offset(x, 19), Offset(x, i % 7 == 0 ? 30 : 24), pen);
    }
    canvas.restore();

    for (final x in [29.0, 145.0]) {
      canvas.save();
      canvas.translate(x, 26.5);
      canvas.rotate(turns.value * math.pi * 2);
      canvas.scale(.85);
      canvas.drawCircle(
        Offset.zero,
        23,
        pen
          ..style = PaintingStyle.fill
          ..color = const Color(0xff121319),
      );
      canvas.drawCircle(
        Offset.zero,
        19.5,
        pen..color = const Color(0xffeae4ce),
      );
      canvas.drawCircle(Offset.zero, 16, pen..color = const Color(0xfffbf8ea));
      canvas.drawCircle(
        Offset.zero,
        13.2,
        pen..color = const Color(0xff21232a),
      );
      pen.color = const Color(0xfffaf7e9);
      for (var tooth = 0; tooth < 6; tooth++) {
        canvas.drawRRect(
          RRect.fromLTRBR(-2.7, -15.5, 2.7, -8, const Radius.circular(1.5)),
          pen,
        );
        canvas.rotate(math.pi / 3);
      }
      canvas.drawArc(
        const Rect.fromLTWH(-21, -21, 42, 42),
        math.pi + .28,
        1.48,
        false,
        pen
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = Colors.white70,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Reels oldDelegate) =>
      turns != oldDelegate.turns || paper != oldDelegate.paper;
}
