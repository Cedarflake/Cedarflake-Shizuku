import 'package:material_ui/material_ui.dart';

/// Switch inks at the point of equal contrast. Blending light and dark ink
/// through the surface color can briefly hide a label during selection.
Color Function(Color) contrastingInk(Color regular, Color selected) {
  final normal = regular.computeLuminance() + .05;
  final active = selected.computeLuminance() + .05;
  return (Color background) {
    final surface = background.computeLuminance() + .05;
    double contrast(double ink) =>
        ink > surface ? ink / surface : surface / ink;
    return contrast(active) > contrast(normal) ? selected : regular;
  };
}

/// Printed surfaces keep dark lettering in both themes. The surrounding UI
/// and all actions outside the print continue to use the active color scheme.
enum AfterglowTone {
  sea(
    Color(0xffb2efdf),
    Color(0xffa1e1d5),
    Color(0xff0a4039),
    Color(0xff007465),
  ),
  melon(
    Color(0xffffcca7),
    Color(0xffffb986),
    Color(0xff54230f),
    Color(0xffae4118),
  ),
  berry(
    Color(0xfffdcee3),
    Color(0xffffbbd6),
    Color(0xff581332),
    Color(0xffbc3263),
  ),
  citrus(
    Color(0xffe0f4a2),
    Color(0xffd5ed81),
    Color(0xff31440b),
    Color(0xff577819),
  ),
  iris(
    Color(0xffded2ff),
    Color(0xffccb9ff),
    Color(0xff39215e),
    Color(0xff6841ae),
  ),
  blue(
    Color(0xffcbdcff),
    Color(0xffb8cfff),
    Color(0xff192c64),
    Color(0xff3857bd),
  );

  const AfterglowTone(this._light, this._dark, this.ink, this.accent);

  final Color _light;
  final Color _dark;
  final Color ink;
  final Color accent;

  Color surface(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? _dark : _light;
}

void paintGlint(Canvas canvas, Offset center, double radius, Color color) {
  canvas.save();
  canvas.translate(center.dx, center.dy);
  canvas.scale(radius / 19);
  canvas.drawPath(
    Path()
      ..moveTo(0, -19)
      ..cubicTo(2, -5, 5, -2, 17, 0)
      ..cubicTo(5, 2, 2, 5, 0, 19)
      ..cubicTo(-2, 5, -5, 2, -17, 0)
      ..cubicTo(-5, -2, -2, -5, 0, -19)
      ..close(),
    Paint()..color = color,
  );
  canvas.restore();
}

class RecordGrooves extends CustomPainter {
  const RecordGrooves({
    this.surface = const Color(0xff16141d),
    this.lines = const Color(0x35d7ccea),
  });
  final Color surface, lines;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    final brush = Paint()..color = surface;
    canvas.drawCircle(c, r, brush);
    brush
      ..style = PaintingStyle.stroke
      ..strokeWidth = .75
      ..color = lines;
    for (var i = r - 3; i > r * .40; i -= 2.4) {
      canvas.drawCircle(c, i, brush);
    }
    const sheen = SweepGradient(
      colors: [
        Color(0x00fff6fa),
        Color(0x56eee7ff),
        Color(0x00fff6fa),
        Color(0x00ffffff),
        Color(0x3dede3ff),
        Color(0x00ffffff),
        Color(0x30d6dbff),
        Color(0x00fff6fa),
        Color(0x32ffffff),
        Color(0x00fff6fa),
      ],
      stops: [0, .085, .20, .32, .38, .49, .57, .68, .90, 1],
    );
    brush
      ..style = PaintingStyle.fill
      ..shader = sheen.createShader(Offset.zero & size);
    canvas.drawCircle(c, r, brush);
  }

  @override
  bool shouldRepaint(RecordGrooves oldDelegate) =>
      oldDelegate.surface != surface || oldDelegate.lines != lines;
}
