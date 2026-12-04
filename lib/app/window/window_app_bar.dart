import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

import '../../l10n/app_localizations.dart';
import '../presentation/shizuku_layout.dart';

class WindowAppBar extends StatelessWidget {
  const WindowAppBar({
    this.title,
    this.leading,
    this.backgroundColor,
    this.nativeRegions = true,
    super.key,
  });

  final Widget? title;
  final Widget? leading;
  final Color? backgroundColor;
  final bool nativeRegions;

  @override
  Widget build(BuildContext context) {
    final caption = title ?? Text(AppLocalizations.of(context).appName);
    const dragSpace = SizedBox.expand();
    return SizedBox(
      height: windowAppBarHeight,
      child: Padding(
        padding: const EdgeInsets.only(top: windowAppBarTopPadding),
        child: AppBar(
          primary: false,
          automaticallyImplyLeading: false,
          toolbarHeight: windowControlSize,
          backgroundColor:
              backgroundColor ?? Theme.of(context).colorScheme.surfaceDim,
          elevation: 0,
          scrolledUnderElevation: 0,
          leadingWidth: 80,
          leading: leading,
          titleSpacing: leading == null ? 24 : 0,
          title: nativeRegions ? DragToMoveArea(child: caption) : caption,
          flexibleSpace: nativeRegions
              ? DragToMoveArea(child: dragSpace)
              : dragSpace,
          actions: const [SizedBox(width: windowControlsWidth)],
        ),
      ),
    );
  }
}
