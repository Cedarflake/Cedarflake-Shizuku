import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../presentation/shizuku_icon.dart';
import '../presentation/shizuku_layout.dart';
import 'window_drag_region.dart';

class WindowAppBar extends StatelessWidget {
  const WindowAppBar({
    this.title,
    this.leading,
    this.search,
    this.browser,
    this.backgroundColor,
    this.nativeRegions = true,
    super.key,
  });

  final Widget? title;
  final Widget? leading;
  final Widget? search;
  final ({double width, double railWidth})? browser;
  final Color? backgroundColor;
  final bool nativeRegions;

  @override
  Widget build(BuildContext context) {
    final caption = title;
    final layout = browser;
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
        title: layout != null
            ? _BrandTitle(
                width: layout.width,
                railWidth: layout.railWidth,
                search: search,
                nativeRegions: nativeRegions,
              )
            : nativeRegions && caption != null
            ? WindowDragRegion(child: caption)
            : caption,
        flexibleSpace: nativeRegions
            ? const WindowDragRegion(child: dragSpace)
            : dragSpace,
        actions: const [SizedBox(width: windowControlsWidth)],
      ),
    );
  }
}

class _BrandTitle extends StatelessWidget {
  const _BrandTitle({
    required this.width,
    required this.railWidth,
    required this.search,
    required this.nativeRegions,
  });

  final double width;
  final double railWidth;
  final Widget? search;
  final bool nativeRegions;

  @override
  Widget build(BuildContext context) {
    const searchGap = 24.0;
    final available = width - navigationRailWidth - windowControlsWidth;
    final brandWidth = WindowBrand.widthOf(context) + searchGap;
    final showBrand =
        search == null || available >= brandWidth + fullSearchWidth;
    const brand = WindowBrand();
    final caption = nativeRegions
        ? const WindowDragRegion(child: brand)
        : brand;
    return LayoutBuilder(
      builder: (context, box) {
        // Both layouts use the same rail width, even when the spring reverses.
        final travel = railWidth - navigationRailWidth;
        final expanded = ((available - box.maxWidth) / travel).clamp(0.0, 1.0);
        final opacity = 1 - const Interval(0, .4).transform(expanded);
        return Row(
          children: [
            if (showBrand)
              SizedBox(
                width: (1 - expanded) * brandWidth,
                height: windowAppBarHeight,
                child: Stack(
                  children: [
                    if (opacity > 0)
                      PositionedDirectional(
                        end: searchGap,
                        top: 0,
                        bottom: 0,
                        child: Opacity(opacity: opacity, child: caption),
                      ),
                  ],
                ),
              ),
            if (search != null)
              Expanded(
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: search,
                ),
              ),
          ],
        );
      },
    );
  }
}

class WindowBrand extends StatelessWidget {
  const WindowBrand({super.key});

  static const iconSize = 28.0;
  static const _gap = 8.0;

  static TextStyle _style(BuildContext context) {
    final theme = Theme.of(context);
    return theme.textTheme.titleLarge!.copyWith(
      color: theme.colorScheme.onSurface,
      fontSize: 20,
      fontWeight: FontWeight.w400,
    );
  }

  static double widthOf(BuildContext context) =>
      iconSize +
      _gap +
      TextPainter.computeWidth(
        text: TextSpan(
          text: AppLocalizations.of(context).appName,
          style: MediaQuery.boldTextOf(context)
              ? _style(context).copyWith(fontWeight: FontWeight.bold)
              : _style(context),
        ),
        locale: Localizations.maybeLocaleOf(context),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      );

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      ShizukuIcon(size: iconSize, color: Theme.of(context).colorScheme.primary),
      const SizedBox(width: _gap),
      Flexible(
        child: Text(
          AppLocalizations.of(context).appName,
          style: _style(context),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    ],
  );
}
