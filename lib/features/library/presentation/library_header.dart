import 'package:material_ui/material_ui.dart';

import '../../../app/presentation/panel_header.dart';
import '../../../l10n/app_localizations.dart';
import '../application/library_browser.dart';
import '../domain/library_browse.dart';
import 'collection_header.dart';

class LibraryHeader extends StatelessWidget {
  const LibraryHeader({
    required this.browser,
    required this.sourceCount,
    required this.locateButton,
    required this.enabled,
    required this.playCollection,
    super.key,
  });
  final LibraryBrowser browser;
  final Widget locateButton;
  final int sourceCount;
  final bool enabled;
  final ValueChanged<LibrarySelection>? playCollection;

  static const _tabs = [
    LibrarySection.songs,
    LibrarySection.albums,
    LibrarySection.artists,
    LibrarySection.genres,
  ];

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
      LibrarySection.folders => s.folderCount(
        browser.searching ? results.groups.length : sourceCount,
      ),
      LibrarySection.songs => s.groupCount(results.songs.length),
    };
  }

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final inFolder = browser.current?.key.section == LibrarySection.folders;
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

    return PanelHeader(
      child: Row(
        children: [
          Expanded(
            child: inFolder
                ? Padding(
                    padding: const EdgeInsetsDirectional.only(start: 12),
                    child: CollectionHeader(
                      browser: browser,
                      onPlay: playCollection,
                      count: count,
                    ),
                  )
                : _heading(context, s),
          ),
          if (enabled) ...[
            if (!inFolder) ?count,
            locateButton,
            LibrarySortMenu(browser: browser),
            const SizedBox(width: 16),
          ],
        ],
      ),
    );
  }

  String _resultTitle(AppLocalizations s) {
    final label = sectionName(s, browser.searchType);
    final scope = browser.searchScope;
    return scope == null ? label : s.scopedResults(label, groupName(s, scope));
  }

  Widget _heading(BuildContext context, AppLocalizations s) {
    if (browser.searching || browser.section == LibrarySection.folders) {
      return Padding(
        padding: const EdgeInsetsDirectional.only(start: 24),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            browser.searching ? _resultTitle(s) : s.folders,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
      );
    }
    return DefaultTabController(
      length: _tabs.length,
      initialIndex: _tabs.indexOf(browser.section),
      child: LayoutBuilder(
        builder: (context, box) {
          final large = MediaQuery.textScalerOf(context).scale(14) > 18;
          final inset = box.maxWidth < 420 || large ? 10.0 : 16.0;
          return TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            dividerHeight: 0,
            splashBorderRadius: const BorderRadius.vertical(
              top: Radius.circular(12),
            ),
            padding: EdgeInsetsDirectional.only(start: 24 - inset, end: 8),
            labelPadding: EdgeInsets.symmetric(horizontal: inset),
            onTap: (i) => browser.selectTab(_tabs[i]),
            tabs: [
              for (final section in _tabs)
                Tab(
                  key: ValueKey('library-${section.name}-tab'),
                  text: sectionName(s, section),
                ),
            ],
          );
        },
      ),
    );
  }
}
