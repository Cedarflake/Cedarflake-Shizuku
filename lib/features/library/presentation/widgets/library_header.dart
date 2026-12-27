import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/presentation/panel_header.dart';
import '../../../../app/presentation/shape_hit_region.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/browsing/library_browser.dart';
import '../../domain/library_browse.dart';
import '../library_labels.dart';
import '../motion/browse_motion.dart';
import 'collection_header.dart';

class LibraryHeader extends StatelessWidget {
  const LibraryHeader({
    required this.browser,
    required this.locateButton,
    required this.enabled,
    this.showRecord = false,
    this.toggleRecord,
    super.key,
  });
  final LibraryBrowser browser;
  final Widget locateButton;
  final bool enabled;
  final bool showRecord;
  final VoidCallback? toggleRecord;

  static const tabs = LibrarySection.values;

  String _count(AppLocalizations s) {
    final results = browser.results;
    if (browser.current?.key.section == LibrarySection.folders) {
      return results.songs.isEmpty && results.groups.isNotEmpty
          ? s.folderCount(results.groups.length)
          : s.groupCount(results.songs.length);
    }
    if (browser.current != null) {
      return s.groupCount(results.songs.length);
    }
    return switch (browser.sortScope) {
      LibrarySection.albums => s.albumCount(results.groups.length),
      LibrarySection.artists => s.artistCount(results.groups.length),
      LibrarySection.genres => s.genreCount(results.groups.length),
      LibrarySection.folders => s.folderCount(results.groups.length),
      LibrarySection.songs => s.groupCount(results.songs.length),
    };
  }

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final count = !enabled || browser.failed || browser.loading
        ? null
        : Padding(
            padding: const EdgeInsetsDirectional.only(start: 8, end: 4),
            child: Text(
              _count(s),
              maxLines: 1,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          );

    final colors = theme.colorScheme;
    final chip = Color.alphaBlend(
      colors.primary.withValues(alpha: .11),
      colors.surfaceBright,
    );
    final scaler = MediaQuery.textScalerOf(context);
    final scale = scaler.scale(14) / 14;
    final labelWidth = browser.searching
        ? 0.0
        : TextPainter.computeWidth(
            text: TextSpan(
              text: tabs.map((tab) => sectionName(s, tab)).join(),
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            textScaler: scaler,
            textDirection: Directionality.of(context),
            locale: Localizations.localeOf(context),
          );
    return PanelHeader(
      divider: false,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(start: 18, end: 14),
        child: LayoutBuilder(
          builder: (context, box) {
            // The locator can appear while scrolling. Its presence must not
            // change the tab widths or push the selected tab out of view.
            final spare = box.maxWidth - labelWidth - 96;
            final symbolsOnly = spare < 118 || scaler.scale(14) > 29;
            final icons = spare >= 330 || symbolsOnly;
            final tight = spare < 185;
            final showCount = browser.searching
                ? box.maxWidth > 360 * scale
                : spare >
                      (icons
                              ? 334
                              : tight
                              ? 105
                              : 185) +
                          112 * scale;
            return Row(
              children: [
                Expanded(
                  child: browser.searching
                      ? Text(
                          _resultTitle(s),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleLarge,
                        )
                      : _LibraryTabs(
                          browser: browser,
                          chip: chip,
                          icons: icons,
                          tight: tight,
                          symbolsOnly: symbolsOnly,
                        ),
                ),
                if (enabled) ...[
                  if (showCount) ?count,
                  locateButton,
                  if (toggleRecord != null)
                    IconButton(
                      key: const ValueKey('album-shelf-mode'),
                      tooltip: showRecord ? s.showAlbumGrid : s.showAlbumShelf,
                      style: IconButton.styleFrom(
                        backgroundColor: chip,
                        foregroundColor: colors.onSurface,
                      ),
                      onPressed: toggleRecord,
                      icon: Icon(
                        showRecord
                            ? Symbols.grid_view_rounded
                            : Symbols.album_rounded,
                      ),
                    ),
                  LibrarySortMenu(browser: browser),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  String _resultTitle(AppLocalizations s) {
    final label = sectionName(s, browser.searchType);
    final scope = browser.searchScope;
    return scope == null ? label : s.scopedResults(label, groupName(s, scope));
  }
}

class _LibraryTabs extends StatefulWidget {
  const _LibraryTabs({
    required this.browser,
    required this.chip,
    required this.icons,
    required this.tight,
    required this.symbolsOnly,
  });

  final LibraryBrowser browser;
  final Color chip;
  final bool icons;
  final bool tight;
  final bool symbolsOnly;

  @override
  State<_LibraryTabs> createState() => _LibraryTabsState();
}

class _LibraryTabsState extends State<_LibraryTabs> {
  final _surfaces = [for (final _ in LibraryHeader.tabs) GlobalKey()];
  LibrarySection? _hovered;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addHighlightModeListener(_highlightChanged);
  }

  void _highlightChanged(FocusHighlightMode mode) {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    FocusManager.instance.removeHighlightModeListener(_highlightChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const tabs = LibraryHeader.tabs;
    final _LibraryTabs(:browser, :chip, :icons, :tight, :symbolsOnly) = widget;
    final s = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final reduced = reduceBrowseMotion(context);
    final duration = reduced ? Duration.zero : Durations.medium2;
    final onChip = colors.onSurface.computeLuminance() + .05;
    final onSelection = colors.onPrimary.computeLuminance() + .05;
    Color inkFor(Color color) {
      final surface = color.computeLuminance() + .05;
      double contrast(double ink) =>
          ink > surface ? ink / surface : surface / ink;
      return contrast(onSelection) > contrast(onChip)
          ? colors.onPrimary
          : colors.onSurface;
    }

    Widget tab(LibrarySection section) {
      final selected = section == browser.section;
      final symbol = switch (section) {
        LibrarySection.songs => Symbols.music_note_rounded,
        LibrarySection.albums => Symbols.album_rounded,
        LibrarySection.artists => Symbols.artist_rounded,
        LibrarySection.genres => Symbols.piano_rounded,
        LibrarySection.folders => Symbols.folder_rounded,
      };

      final label = sectionName(s, section);
      final inset = symbolsOnly
          ? 16.0
          : tight
          ? 9.0
          : icons
          ? 16.0
          : 14.0;
      return Tab(
        key: ValueKey('library-${section.name}-tab'),
        height: 48,
        child: TweenAnimationBuilder<double>(
          duration: duration,
          curve: Curves.easeInOut,
          tween: Tween(end: selected ? 1.0 : 0.0),
          builder: (context, t, _) {
            // The visible chip is 42 dp tall. Larger radii reach a capsule
            // before the animation has finished.
            final radius = Radius.circular(9 + 12 * t);
            const cap = Radius.circular(21);
            final corners = BorderRadiusDirectional.horizontal(
              start: section == tabs.first ? cap : radius,
              end: section == tabs.last ? cap : radius,
            );
            final focused =
                Focus.of(context).hasPrimaryFocus &&
                FocusManager.instance.highlightMode ==
                    FocusHighlightMode.traditional;
            final background = Color.lerp(chip, colors.primary, t)!;
            // Keep the title legible when the fill crosses from dark to light.
            final ink = inkFor(background);
            final icon = Icon(
              symbol,
              size: symbolsOnly ? 22 : 19,
              color: ink,
              fill: t,
            );
            return TweenAnimationBuilder<double>(
              duration: reduced ? Duration.zero : Durations.short3,
              tween: Tween(end: _hovered == section ? .08 : 0),
              builder: (context, highlight, child) => Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 1.5,
                  vertical: 3,
                ),
                child: DecoratedBox(
                  key: _surfaces[section.index],
                  decoration: BoxDecoration(
                    color: Color.alphaBlend(
                      ink.withValues(alpha: highlight),
                      background,
                    ),
                    borderRadius: corners,
                  ),
                  child: Container(
                    padding: EdgeInsets.symmetric(horizontal: inset),
                    alignment: Alignment.center,
                    foregroundDecoration: focused
                        ? BoxDecoration(
                            borderRadius: corners,
                            border: Border.all(color: ink, width: 2),
                          )
                        : null,
                    child: child,
                  ),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (symbolsOnly)
                    Tooltip(message: label, child: icon)
                  else ...[
                    if (icons) ...[icon, const SizedBox(width: 7)],
                    Text(
                      label,
                      style: Theme.of(context).textTheme.titleSmall
                          ?.copyWith(color: ink, fontWeight: FontWeight.w600),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      );
    }

    // Retire the controller with its strip. Reusing its animation across
    // motion settings would keep listeners from the outgoing header alive.
    return DefaultTabController(
      key: ValueKey(reduced),
      initialIndex: tabs.indexOf(browser.section),
      length: tabs.length,
      animationDuration: duration,
      child: ShapeHitRegion.group(
        surfaces: _surfaces,
        child: TabBar(
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          dividerHeight: 0,
          indicator: const BoxDecoration(),
          splashBorderRadius: BorderRadius.circular(22),
          overlayColor: const WidgetStateProperty<Color?>.fromMap({
            WidgetState.hovered: Colors.transparent,
            WidgetState.focused: Colors.transparent,
          }),
          onHover: (over, i) =>
              setState(() => _hovered = over ? tabs[i] : null),
          labelPadding: EdgeInsets.zero,
          onTap: (i) => browser.selectTab(tabs[i]),
          tabs: [for (final section in tabs) tab(section)],
        ),
      ),
    );
  }
}
