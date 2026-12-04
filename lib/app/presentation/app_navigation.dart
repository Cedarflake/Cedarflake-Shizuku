import 'package:material_navigation/material_navigation.dart' as nav;
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

import '../../l10n/app_localizations.dart';
import 'shizuku_layout.dart';

class AppNavigation extends StatefulWidget {
  const AppNavigation({
    required this.wide,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.onImport,
    required this.onSettings,
    this.menuFocus,
    this.importFocus,
    this.nativeRegions = true,
    super.key,
  });

  final bool wide;
  final int? selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final VoidCallback? onImport;
  final VoidCallback onSettings;
  final FocusNode? menuFocus;
  final FocusNode? importFocus;
  final bool nativeRegions;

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
    final reducedMotion =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.reduceMotionOf(context);
    final motion = reducedMotion
        ? const nav.NavigationMotion.standard(duration: Duration.zero)
        : const nav.NavigationMotion.expressive();
    const style = nav.NavigationRailStyle(topSpace: 0, headerSpace: 24);
    final railStyle = nav.NavigationRailStyle.of(context, style);
    return nav.NavigationRail(
      key: const ValueKey('navigation-rail'),
      selectedIndex: widget.selectedIndex,
      onDestinationSelected: widget.onDestinationSelected,
      minWidth: navigationRailWidth,
      expandedWidth: expandedNavigationWidth,
      expandedIndicatorSize: nav.NavigationIndicatorSize.fill,
      motion: motion,
      modalMotion: reducedMotion
          ? motion
          : const nav.NavigationMotion.expressive(
              spring: nav.NavigationMotion.fastSpatial,
            ),
      style: style,
      floatingActionButton: Builder(
        builder: (context) {
          final rail = _rail = nav.NavigationRail.of(context);
          return AnimatedBuilder(
            animation: rail.expandAnimation,
            builder: (context, _) {
              final progress = rail.expandAnimation.value.clamp(0.0, 1.0);
              final collapsedMargin =
                  (navigationRailWidth - railStyle.collapsedIndicatorWidth!) /
                  2;
              final margin =
                  collapsedMargin +
                  (railStyle.expandedPillHorizontalMargin! - collapsedMargin) *
                      progress;
              return LayoutBuilder(
                builder: (context, constraints) {
                  // The rail already supplies the start margin for this slot.
                  final width = (constraints.maxWidth - margin).clamp(
                    0.0,
                    double.infinity,
                  );
                  return SizedBox(
                    width: width,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _NavigationHeader(
                          progress: progress,
                          nativeRegions: widget.nativeRegions,
                          menuEndPadding:
                              (railStyle.collapsedIndicatorWidth! -
                                  windowControlSize) /
                              2 *
                              (1 - progress),
                          menu: ValueListenableBuilder<bool>(
                            valueListenable: rail.openListenable,
                            builder: (context, open, _) => IconButton(
                              key: const ValueKey('navigation-menu'),
                              focusNode: widget.menuFocus,
                              tooltip: open
                                  ? strings.collapseNavigation
                                  : strings.navigation,
                              style: IconButton.styleFrom(
                                fixedSize: const Size.square(windowControlSize),
                              ),
                              onPressed: () {
                                widget.menuFocus?.requestFocus();
                                FocusManager.instance
                                    .applyFocusChangesIfNeeded();
                                if (widget.wide) {
                                  rail.toggle();
                                } else {
                                  rail.toggleModal();
                                }
                              },
                              icon: Icon(
                                open
                                    ? Symbols.menu_open_rounded
                                    : Symbols.menu_rounded,
                              ),
                            ),
                          ),
                        ),
                        SizedBox(height: railStyle.fabSpace),
                        FloatingActionButton.extended(
                          key: const ValueKey('import-folder'),
                          heroTag: 'import-folder',
                          focusNode: widget.importFocus,
                          tooltip: strings.importFolder,
                          onPressed: widget.onImport == null
                              ? null
                              : () {
                                  _closeModal();
                                  widget.onImport!();
                                },
                          extendedPadding: EdgeInsets.zero,
                          label: SizedBox(
                            width: width,
                            height: 56,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                const Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  child: Padding(
                                    padding: EdgeInsetsDirectional.only(
                                      start: 16,
                                    ),
                                    child: Icon(
                                      Symbols.create_new_folder_rounded,
                                    ),
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 48,
                                  ),
                                  child: Opacity(
                                    opacity: progress,
                                    child: Center(
                                      child: Text(
                                        strings.importFolder,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              );
            },
          );
        },
      ),
      destinations: [
        nav.NavigationDestination(
          icon: const Icon(
            Symbols.library_music_rounded,
            key: ValueKey('library-destination'),
          ),
          selectedIcon: const Icon(
            Symbols.library_music_rounded,
            fill: 1,
            key: ValueKey('library-destination'),
          ),
          label: strings.library,
        ),
      ],
      trailing: Align(
        alignment: AlignmentDirectional.centerStart,
        child: SizedBox(
          width: navigationRailWidth,
          height: 64,
          child: Center(
            child: IconButton(
              key: const ValueKey('settings'),
              tooltip: strings.settings,
              icon: Icon(
                Symbols.settings_rounded,
                fill: widget.selectedIndex == null ? 1 : 0,
              ),
              onPressed: () {
                _closeModal();
                widget.onSettings();
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _NavigationHeader extends StatelessWidget {
  const _NavigationHeader({
    required this.progress,
    required this.nativeRegions,
    required this.menuEndPadding,
    required this.menu,
  });

  final double progress;
  final bool nativeRegions;
  final double menuEndPadding;
  final Widget menu;

  @override
  Widget build(BuildContext context) {
    final brand = ClipRect(
      child: Padding(
        padding: const EdgeInsetsDirectional.only(end: windowControlSize + 8),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: Opacity(
            opacity: progress,
            child: Text(
              AppLocalizations.of(context).appName,
              style: Theme.of(context).textTheme.titleLarge,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ),
    );
    return SizedBox(
      height: windowCaptionHeight,
      child: Stack(
        fit: StackFit.expand,
        children: [
          nativeRegions ? DragToMoveArea(child: brand) : brand,
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Padding(
              padding: EdgeInsetsDirectional.only(end: menuEndPadding),
              child: menu,
            ),
          ),
        ],
      ),
    );
  }
}
