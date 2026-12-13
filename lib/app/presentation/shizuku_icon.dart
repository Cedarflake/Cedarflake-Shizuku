import 'package:material_ui/material_ui.dart';

class ShizukuIcon extends StatelessWidget {
  const ShizukuIcon({required this.size, this.color, super.key});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/branding/shizuku.png',
    width: size,
    height: size,
    fit: BoxFit.contain,
    color: color,
    colorBlendMode: BlendMode.srcIn,
    filterQuality: FilterQuality.medium,
    excludeFromSemantics: true,
  );
}
