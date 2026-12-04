import 'package:material_ui/material_ui.dart';

class SupportingLayout extends StatelessWidget {
  const SupportingLayout({required this.child, this.panel, super.key});
  final Widget child;
  final Widget? panel;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final wide =
          constraints.maxWidth >= 880 &&
          MediaQuery.textScalerOf(context).scale(14) < 22;
      return Row(
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                Visibility(
                  visible: panel == null || wide,
                  maintainState: true,
                  child: child,
                ),
                if (panel != null && !wide) panel!,
              ],
            ),
          ),
          if (panel != null && wide) ...[
            const SizedBox(width: 16),
            SizedBox(width: 360, child: panel),
          ],
        ],
      );
    },
  );
}
