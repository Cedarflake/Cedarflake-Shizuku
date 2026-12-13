import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

import '../../l10n/app_localizations.dart';
import '../presentation/shizuku_layout.dart';

class WindowAppBar extends StatelessWidget {
  const WindowAppBar({
    this.title,
    this.leading,
    this.search,
    this.backgroundColor,
    this.nativeRegions = true,
    super.key,
  });

  final Widget? title;
  final Widget? leading;
  final Widget? search;
  final Color? backgroundColor;
  final bool nativeRegions;

  @override
  Widget build(BuildContext context) {
    final caption = title ?? Text(AppLocalizations.of(context).appName);
    const dragSpace = SizedBox.expand();
    return SizedBox(
      height: windowAppBarHeight,
      child: AppBar(
        primary: false,
        automaticallyImplyLeading: false,
        toolbarHeight: windowAppBarHeight,
        backgroundColor:
            backgroundColor ?? Theme.of(context).colorScheme.surfaceDim,
        elevation: 0,
        scrolledUnderElevation: 0,
        leadingWidth: 80,
        leading: leading,
        titleSpacing: leading == null ? 24 : 0,
        title: search == null
            ? (nativeRegions ? DragToMoveArea(child: caption) : caption)
            : LayoutBuilder(
                builder: (context, box) {
                  return Row(
                    children: [
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: box.maxWidth * .36,
                        ),
                        child: nativeRegions
                            ? DragToMoveArea(child: caption)
                            : caption,
                      ),
                      SizedBox(width: box.maxWidth < 440 ? 16 : 24),
                      Expanded(
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: search,
                        ),
                      ),
                    ],
                  );
                },
              ),
        flexibleSpace: nativeRegions
            ? DragToMoveArea(child: dragSpace)
            : dragSpace,
        actions: const [SizedBox(width: windowControlsWidth)],
      ),
    );
  }
}
