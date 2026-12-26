import 'package:material_ui/material_ui.dart';

import '../../../../app/presentation/panel_header.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/browsing/library_browser.dart';
import '../../domain/library_browse.dart';
import 'collection_header.dart';

class LibraryHeader extends StatelessWidget {
  const LibraryHeader({
    required this.browser,
    required this.locateButton,
    required this.enabled,
    super.key,
  });
  final LibraryBrowser browser;
  final Widget locateButton;
  final bool enabled;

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

    final heading = _heading(context, s);
    final scaler = MediaQuery.textScalerOf(context);
    final scale = scaler.scale(14) / 14;
    // Reserve the tab labels and their padding before showing the optional count.
    final labelsWidth = browser.searching || count == null
        ? 0.0
        : TextPainter.computeWidth(
            text: TextSpan(
              text: tabs.map((tab) => sectionName(s, tab)).join(),
              style: theme.tabBarTheme.labelStyle ?? theme.textTheme.titleSmall,
            ),
            textScaler: scaler,
            textDirection: Directionality.of(context),
            locale: Localizations.localeOf(context),
          );
    final tabsWidth =
        labelsWidth + _tabInset(context) * (tabs.length * 2 - 1) + 32;
    return PanelHeader(
      child: LayoutBuilder(
        builder: (context, box) => Row(
          children: [
            Expanded(child: heading),
            if (enabled) ...[
              if (browser.searching || box.maxWidth >= tabsWidth + 180 * scale)
                ?count,
              locateButton,
              LibrarySortMenu(browser: browser),
              const SizedBox(width: 16),
            ],
          ],
        ),
      ),
    );
  }

  String _resultTitle(AppLocalizations s) {
    final label = sectionName(s, browser.searchType);
    final scope = browser.searchScope;
    return scope == null ? label : s.scopedResults(label, groupName(s, scope));
  }

  double _tabInset(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(14) > 18 ? 10 : 16;

  Widget _heading(BuildContext context, AppLocalizations s) {
    if (browser.searching) {
      return Padding(
        padding: const EdgeInsetsDirectional.only(start: 24),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            _resultTitle(s),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
      );
    }
    // Keep the labels in place when the count or folder locator changes.
    final inset = _tabInset(context);
    return TabBar(
      isScrollable: true,
      tabAlignment: TabAlignment.start,
      dividerHeight: 0,
      splashBorderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
      padding: EdgeInsetsDirectional.only(start: 24 - inset, end: 8),
      labelPadding: EdgeInsets.symmetric(horizontal: inset),
      onTap: (i) => browser.selectTab(tabs[i]),
      tabs: [
        for (final section in tabs)
          Tab(
            key: ValueKey('library-${section.name}-tab'),
            text: sectionName(s, section),
          ),
      ],
    );
  }
}
