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
    super.key,
  });
  final LibraryBrowser browser;
  final Widget locateButton;
  final int sourceCount;
  final bool enabled;

  String _count(AppLocalizations s) {
    final results = browser.results;
    if (browser.current?.key.section == LibrarySection.folders) {
      return results.songs.isEmpty && results.groups.isNotEmpty
          ? s.folderCount(results.groups.length)
          : s.groupCount(results.songs.length);
    }
    if (browser.searching ||
        browser.current != null ||
        browser.section == LibrarySection.songs) {
      return s.groupCount(results.songs.length);
    }
    return switch (browser.section) {
      LibrarySection.albums => s.albumCount(results.groups.length),
      LibrarySection.artists => s.artistCount(results.groups.length),
      LibrarySection.genres => s.genreCount(results.groups.length),
      LibrarySection.folders => s.folderCount(sourceCount),
      LibrarySection.songs => s.groupCount(results.songs.length),
    };
  }

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        final large = MediaQuery.textScalerOf(context).scale(14) > 18;
        final inset = box.maxWidth < 530 || large ? 10.0 : 16.0;
        return PanelHeader(
          child: Row(
            children: [
              Expanded(
                child: browser.searching
                    ? Padding(
                        padding: const EdgeInsetsDirectional.only(start: 24),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 48),
                          child: Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: Text(
                              s.searchResults,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleLarge,
                            ),
                          ),
                        ),
                      )
                    : TabBar(
                        isScrollable: true,
                        tabAlignment: TabAlignment.start,
                        dividerHeight: 0,
                        splashBorderRadius: const BorderRadius.vertical(
                          top: Radius.circular(12),
                        ),
                        padding: EdgeInsetsDirectional.only(
                          start: 24 - inset,
                          end: 8,
                        ),
                        labelPadding: EdgeInsets.symmetric(horizontal: inset),
                        onTap: (i) => browser.select(LibrarySection.values[i]),
                        tabs: [
                          for (final section in LibrarySection.values)
                            Tab(
                              key: ValueKey('library-${section.name}-tab'),
                              text: sectionName(s, section),
                            ),
                        ],
                      ),
              ),
              if (enabled) ...[
                if (!browser.failed && !browser.loading)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(start: 8, end: 4),
                    child: Text(
                      _count(s),
                      maxLines: 1,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                locateButton,
                LibrarySortMenu(browser: browser),
                const SizedBox(width: 16),
              ],
            ],
          ),
        );
      },
    );
  }
}
