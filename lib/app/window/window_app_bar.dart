import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

import '../../l10n/app_localizations.dart';
import '../presentation/shizuku_layout.dart';

class WindowAppBar extends StatelessWidget {
  const WindowAppBar({
    this.title,
    this.leading,
    this.nativeRegions = true,
    super.key,
  });

  final Widget? title;
  final Widget? leading;
  final bool nativeRegions;

  @override
  Widget build(BuildContext context) {
    final brand = Text(AppLocalizations.of(context).appName);
    const dragSpace = SizedBox.expand();
    return SizedBox(
      height: windowAppBarHeight,
      child: Padding(
        padding: const EdgeInsets.only(top: windowAppBarTopPadding),
        child: AppBar(
          primary: false,
          automaticallyImplyLeading: false,
          toolbarHeight: windowControlSize,
          backgroundColor: Theme.of(context).colorScheme.surface,
          elevation: 0,
          scrolledUnderElevation: 0,
          leadingWidth: 80,
          leading: leading,
          titleSpacing: leading == null ? 24 : 0,
          title:
              title ?? (nativeRegions ? DragToMoveArea(child: brand) : brand),
          flexibleSpace: nativeRegions
              ? DragToMoveArea(child: dragSpace)
              : dragSpace,
          actions: const [SizedBox(width: windowControlsWidth)],
        ),
      ),
    );
  }
}
