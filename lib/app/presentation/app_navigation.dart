import 'package:material_navigation/material_navigation.dart' as nav;
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import 'shizuku_layout.dart';
import 'shizuku_scroll_behavior.dart';

class AppNavigation extends StatefulWidget {
  const AppNavigation({
    required this.wide,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.onImport,
    required this.onSettings,
    this.menuFocus,
    this.importFocus,
    super.key,
  });

  final bool wide;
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
    final reducedMotion =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.reduceMotionOf(context);
    final motion = reducedMotion
        ? const nav.NavigationMotion.standard(duration: Duration.zero)
        : const nav.NavigationMotion.expressive();
    final navigationRail = nav.NavigationRail(
      key: const ValueKey('navigation-rail'),
      backgroundColor: Theme.of(context).colorScheme.surfaceDim,
      selectedIndex: widget.selectedIndex,
      onDestinationSelected: widget.onDestinationSelected,
      minWidth: navigationRailWidth,
      expandedWidth: expandedNavigationWidth,
      expandedIndicatorSize: nav.NavigationIndicatorSize.label,
      motion: motion,
      modalMotion: reducedMotion
          ? motion
          : const nav.NavigationMotion.expressive(
              spring: nav.NavigationMotion.fastSpatial,
            ),
      style: const nav.NavigationRailStyle(
        topSpace: 0,
        fabSpace: 0,
        headerSpace: 24,
      ),
      leading: Builder(
        builder: (context) {
          final rail = _rail = nav.NavigationRail.of(context);
          return ValueListenableBuilder<bool>(
            valueListenable: rail.openListenable,
            builder: (context, open, _) => SizedBox(
              height: windowAppBarHeight + 4,
              child: Align(
                alignment: Alignment.topCenter,
                child: Padding(
                  padding: const EdgeInsets.only(top: windowAppBarTopPadding),
                  child: IconButton(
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
                  start: 16,
                  end: 16 + 4 * progress,
                ),
                extendedIconLabelSpacing: 8 * progress,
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
        nav.NavigationDestination(
          icon: const Icon(
            Symbols.folder_rounded,
            key: ValueKey('folders-destination'),
          ),
          selectedIcon: const Icon(
            Symbols.folder_rounded,
            fill: 1,
            key: ValueKey('folders-destination'),
          ),
          label: strings.folders,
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
    // The rail measures its icon and label against the same fixed width.
    return ScrollConfiguration(
      behavior: const ShizukuScrollBehavior(showScrollbars: false),
      child: FocusTraversalGroup(child: navigationRail),
    );
  }
}
