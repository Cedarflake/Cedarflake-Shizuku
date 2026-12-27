import 'dart:math' as math;

import 'package:material_navigation/material_navigation.dart' as nav;
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/library/application/browsing/library_browser.dart';
import '../../l10n/app_localizations.dart';
import '../window/window_app_bar.dart';
import '../window/window_drag_region.dart';
import 'afterglow.dart';
import 'shizuku_layout.dart';
import 'shizuku_scroll_behavior.dart';

const _margin = 20.0;
const _menuGap = 8.0;
const _importPadding = EdgeInsetsDirectional.only(start: 16, end: 20);
const _importGap = 8.0;

nav.NavigationRailIndicatorBuilder _indicatorFor(
  BuildContext context,
  BrowseDestination destination,
) {
  final colors = Theme.of(context).colorScheme;
  final design = switch (destination) {
    BrowseDestination.home => (
      color: colors.secondaryContainer,
      foreground: colors.onSecondaryContainer,
      shape: const StadiumBorder(),
    ),
    BrowseDestination.library => (
      color: colors.primary,
      foreground: colors.onPrimary,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(12),
          bottomRight: Radius.circular(12),
          topRight: Radius.circular(22),
          bottomLeft: Radius.circular(22),
        ),
      ),
    ),
    BrowseDestination.favorites => (
      color: AfterglowTone.berry.surface(context),
      foreground: AfterglowTone.berry.ink,
      shape: const StadiumBorder(),
    ),
    BrowseDestination.playlists => (
      color: AfterglowTone.melon.surface(context),
      foreground: AfterglowTone.melon.ink,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
  };
  final idle = colors.onSurfaceVariant;
  final inkFor = contrastingInk(idle, design.foreground);
  final changesContrast = inkFor(colors.surfaceDim) != inkFor(design.color);
  return (progress) {
    final t = Curves.easeInOutCubic.transform(progress);
    final fill = design.color.withValues(alpha: t);
    return (
      color: fill,
      foreground: changesContrast
          ? inkFor(Color.alphaBlend(fill, colors.surfaceDim))
          : Color.lerp(idle, design.foreground, t)!,
      shape: design.shape,
    );
  };
}

class AppNavigationLayout {
  const AppNavigationLayout._(
    this.destinations,
    this.brandWidth,
    this.expandedWidth,
  );

  final List<nav.NavigationDestination> destinations;
  final double brandWidth;
  final double expandedWidth;

  factory AppNavigationLayout.of(BuildContext context) {
    final strings = AppLocalizations.of(context);
    nav.NavigationDestination item(BrowseDestination destination) {
      final (symbol, label) = switch (destination) {
        BrowseDestination.home => (Symbols.home_rounded, strings.home),
        BrowseDestination.library => (
          Symbols.library_music_rounded,
          strings.library,
        ),
        BrowseDestination.favorites => (
          Symbols.favorite_rounded,
          strings.favorites,
        ),
        BrowseDestination.playlists => (
          Symbols.queue_music_rounded,
          strings.playlists,
        ),
      };
      final key = ValueKey('${destination.name}-destination');
      return nav.NavigationDestination(
        icon: Icon(symbol, key: key),
        railIndicatorBuilder: _indicatorFor(context, destination),
        label: label,
      );
    }

    final destinations = BrowseDestination.values.map(item).toList();
    final brandWidth = WindowBrand.widthOf(context);
    final headerWidth = brandWidth + _menuGap + windowControlSize;
    final fab = FloatingActionButtonTheme.of(context);
    final labelStyle =
        fab.extendedTextStyle ?? Theme.of(context).textTheme.labelLarge!;
    final labelWidth = TextPainter.computeWidth(
      text: TextSpan(
        text: strings.importFolder,
        style: MediaQuery.boldTextOf(context)
            ? labelStyle.copyWith(fontWeight: FontWeight.bold)
            : labelStyle,
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
    );
    final importWidth =
        _importPadding.horizontal +
        (fab.iconSize ?? 24) +
        _importGap +
        labelWidth;
    final style = nav.NavigationRailStyle.of(
      context,
      nav.NavigationRailStyle(
        expandedMinWidth: 2 * _margin + math.max(headerWidth, importWidth),
        expandedPillHorizontalMargin: _margin,
      ),
    );
    final width = style
        .widthForDestinations(context, destinations)
        .ceilToDouble();
    return AppNavigationLayout._(destinations, brandWidth, width);
  }
}

class AppNavigation extends StatefulWidget {
  const AppNavigation({
    required this.layout,
    required this.wide,
    required this.nativeRegions,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.onImport,
    required this.onSettings,
    this.menuFocus,
    this.importFocus,
    super.key,
  });

  final AppNavigationLayout layout;
  final bool wide;
  final bool nativeRegions;
  final int? selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final VoidCallback? onImport;
  final VoidCallback onSettings;
  final FocusNode? menuFocus;
  final FocusNode? importFocus;

  @override
  State<AppNavigation> createState() => _AppNavigationState();
}

class _AppNavigationState extends State<AppNavigation> {
  nav.NavigationRailHandle? _rail;

  @override
  void didUpdateWidget(AppNavigation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.wide != oldWidget.wide && _rail?.isOpen == true) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _rail?.close();
        widget.menuFocus?.requestFocus();
      });
    }
  }

  void _closeModal() {
    if (_rail?.isModal == true) _rail?.close();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final settingsSelected = widget.selectedIndex == null;
    final reducedMotion =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.reduceMotionOf(context);
    final motion = reducedMotion
        ? const nav.NavigationMotion.standard(duration: Duration.zero)
        : const nav.NavigationMotion.expressive();
    final navigationRail = nav.NavigationRail(
      key: const ValueKey('navigation-rail'),
      backgroundColor: colors.surfaceDim,
      selectedIndex: widget.selectedIndex,
      onDestinationSelected: widget.onDestinationSelected,
      minWidth: navigationRailWidth,
      labelBehavior: MediaQuery.textScalerOf(context).scale(12) > 17
          ? nav.NavigationLabelBehavior.none
          : nav.NavigationLabelBehavior.all,
      expandedWidth: widget.layout.expandedWidth,
      expandedIndicatorSize: nav.NavigationIndicatorSize.label,
      motion: motion,
      modalMotion: reducedMotion
          ? motion
          : const nav.NavigationMotion.expressive(
              spring: nav.NavigationMotion.fastSpatial,
            ),
      style: nav.NavigationRailStyle(
        selectionDuration: reducedMotion ? Duration.zero : null,
        topSpace: 0,
        fabSpace: 0,
        headerSpace: 24,
        expandedPillHorizontalMargin: _margin,
      ),
      pinLeading: false,
      leading: Builder(
        builder: (context) {
          final rail = _rail = nav.NavigationRail.of(context);
          return _RailHeader(
            rail: rail,
            layout: widget.layout,
            nativeRegions: widget.nativeRegions,
            menu: ValueListenableBuilder<bool>(
              valueListenable: rail.openListenable,
              builder: (context, open, _) => IconButton(
                key: const ValueKey('navigation-menu'),
                focusNode: widget.menuFocus,
                tooltip: open ? strings.collapseNavigation : strings.navigation,
                style: IconButton.styleFrom(
                  fixedSize: const Size.square(windowControlSize),
                ),
                onPressed: () {
                  widget.menuFocus?.requestFocus();
                  FocusManager.instance.applyFocusChangesIfNeeded();
                  if (widget.wide) {
                    rail.toggle();
                  } else {
                    rail.toggleModal();
                  }
                },
                icon: Icon(
                  open ? Symbols.menu_open_rounded : Symbols.menu_rounded,
                ),
              ),
            ),
          );
        },
      ),
      floatingActionButton: Builder(
        builder: (context) {
          final rail = nav.NavigationRail.of(context);
          return AnimatedBuilder(
            animation: rail.spatialAnimation,
            builder: (context, _) {
              final progress = rail.spatialAnimation.value.clamp(
                0.0,
                double.infinity,
              );
              return FloatingActionButton.extended(
                key: const ValueKey('import-folder'),
                heroTag: 'import-folder',
                elevation: 0,
                hoverElevation: 2,
                focusElevation: 0,
                highlightElevation: 0,
                disabledElevation: 0,
                focusNode: widget.importFocus,
                tooltip: progress == 0 ? strings.importFolder : null,
                onPressed: widget.onImport == null
                    ? null
                    : () {
                        _closeModal();
                        widget.onImport!();
                      },
                extendedPadding: EdgeInsetsDirectional.only(
                  start: _importPadding.start,
                  end:
                      _importPadding.start +
                      (_importPadding.end - _importPadding.start) * progress,
                ),
                extendedIconLabelSpacing: _importGap * progress,
                icon: const Icon(Symbols.create_new_folder_rounded),
                label: ClipRect(
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    widthFactor: progress,
                    child: Opacity(
                      opacity: rail.expandAnimation.value,
                      child: Text(strings.importFolder),
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
      destinations: widget.layout.destinations,
      trailing: Align(
        alignment: AlignmentDirectional.centerStart,
        child: SizedBox(
          width: navigationRailWidth,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Center(
              child: IconButton(
                key: const ValueKey('settings'),
                tooltip: strings.settings,
                isSelected: settingsSelected,
                style: IconButton.styleFrom(
                  fixedSize: const Size.square(48),
                  iconSize: 24,
                  shape: const CircleBorder(),
                  backgroundColor: settingsSelected
                      ? AfterglowTone.sea.surface(context)
                      : null,
                  foregroundColor: settingsSelected
                      ? AfterglowTone.sea.ink
                      : colors.onSurfaceVariant,
                ),
                icon: const Icon(Symbols.settings_rounded),
                selectedIcon: const Icon(Symbols.settings_rounded, fill: 1),
                onPressed: () {
                  _closeModal();
                  widget.onSettings();
                },
              ),
            ),
          ),
        ),
      ),
    );
    // The rail measures its icon and label against the same fixed width.
    return ScrollConfiguration(
      behavior: const ShizukuScrollBehavior(showScrollbars: false),
      child: FocusTraversalGroup(child: navigationRail),
    );
  }
}

class _RailHeader extends StatelessWidget {
  const _RailHeader({
    required this.rail,
    required this.layout,
    required this.menu,
    required this.nativeRegions,
  });

  final nav.NavigationRailHandle rail;
  final AppNavigationLayout layout;
  final Widget menu;
  final bool nativeRegions;

  @override
  Widget build(BuildContext context) {
    const brandStart = (navigationRailWidth - WindowBrand.iconSize) / 2;
    const collapsedInset = (navigationRailWidth - windowControlSize) / 2;
    final expandedInset =
        layout.expandedWidth -
        brandStart -
        layout.brandWidth -
        _menuGap -
        windowControlSize;
    return SizedBox(
      height: windowAppBarHeight + 4,
      child: AnimatedBuilder(
        animation: rail.expandAnimation,
        child: menu,
        builder: (context, button) {
          final t = rail.expandAnimation.value;
          final end = collapsedInset + (expandedInset - collapsedInset) * t;
          final reveal = const Interval(.45, 1).transform(t);
          return Stack(
            children: [
              if (nativeRegions)
                Positioned.fill(bottom: 4, child: const WindowDragRegion()),
              PositionedDirectional(
                top: windowAppBarTopPadding,
                end: end,
                child: button!,
              ),
              if (reveal > 0)
                PositionedDirectional(
                  start: brandStart,
                  end: end + windowControlSize + _menuGap,
                  height: windowAppBarHeight,
                  top: 0,
                  child: IgnorePointer(
                    child: Opacity(
                      opacity: reveal,
                      child: ClipRect(
                        child: OverflowBox(
                          alignment: AlignmentDirectional.centerStart,
                          minWidth: 0,
                          maxWidth: layout.brandWidth,
                          child: const WindowBrand(),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
