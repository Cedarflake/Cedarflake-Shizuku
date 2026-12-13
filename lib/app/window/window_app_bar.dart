import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

import '../../l10n/app_localizations.dart';
import '../presentation/shizuku_icon.dart';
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
    final caption = title;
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
        titleSpacing: 0,
        centerTitle: false,
        title: caption == null
            ? _BrandTitle(search: search, nativeRegions: nativeRegions)
            : nativeRegions
            ? DragToMoveArea(child: caption)
            : caption,
        flexibleSpace: nativeRegions
            ? DragToMoveArea(child: dragSpace)
            : dragSpace,
        actions: const [SizedBox(width: windowControlsWidth)],
      ),
    );
  }
}

class _BrandTitle extends StatelessWidget {
  const _BrandTitle({required this.search, required this.nativeRegions});

  final Widget? search;
  final bool nativeRegions;

  @override
  Widget build(BuildContext context) {
    const markSize = 28.0;
    const labelGap = 8.0;
    const searchGap = 24.0;
    final name = AppLocalizations.of(context).appName;
    final theme = Theme.of(context);
    final style = theme.textTheme.titleLarge!.copyWith(
      color: theme.colorScheme.onSurface,
      fontSize: 20,
      fontWeight: FontWeight.w400,
    );
    final brand = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ShizukuIcon(size: markSize, color: theme.colorScheme.primary),
        const SizedBox(width: labelGap),
        Text(name, style: style, maxLines: 1),
      ],
    );
    final caption = nativeRegions ? DragToMoveArea(child: brand) : brand;
    if (search == null) return caption;

    final textWidth = TextPainter.computeWidth(
      text: TextSpan(text: name, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    );
    final requiredWidth =
        markSize + labelGap + textWidth + searchGap + fullSearchWidth;
    return LayoutBuilder(
      builder: (context, box) => Row(
        children: [
          if (box.maxWidth >= requiredWidth) ...[
            caption,
            const SizedBox(width: searchGap),
          ],
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: search,
            ),
          ),
        ],
      ),
    );
  }
}
