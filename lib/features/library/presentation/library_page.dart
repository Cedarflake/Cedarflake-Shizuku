import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../../app/presentation/scroll_tooltip_dismissal.dart';
import '../../../app/presentation/shizuku_scroll_behavior.dart';
import '../../../l10n/app_localizations.dart';
import '../application/library_browser.dart';
import '../application/library_controller.dart';
import '../domain/library_browse.dart';
import '../domain/library_snapshot.dart';
import 'collection_header.dart';
import 'library_empty_state.dart';
import 'library_groups.dart';
import 'library_header.dart';
import 'library_sources_view.dart';
import 'scan_issues_dialog.dart';
import 'library_songs_view.dart';

class LibraryPage extends StatefulWidget {
  const LibraryPage({
    required this.controller,
    required this.browser,
    required this.onLocate,
    this.selectingFolder = false,
    this.playCollection,
    this.playingSong,
    this.playNext,
    this.addToQueue,
    super.key,
  });

  final LibraryController controller;
  final LibraryTrackReference? playingSong;
  final LibraryBrowser browser;
  final ValueChanged<int> onLocate;
  final bool selectingFolder;
  final ValueChanged<LibrarySelection>? playCollection;
  final ValueChanged<TrackSummary>? playNext;
  final ValueChanged<TrackSummary>? addToQueue;

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  final _locator = LibrarySongLocator();
  LibraryGroup? _revealIn;
  LibraryController get controller => widget.controller;
  LibraryBrowser get browser => widget.browser;

  Widget _locateButton(AppLocalizations strings) {
    const key = ValueKey('library-locate');
    final route = browser.playingFolder(widget.playingSong);
    if (route == null) return _locator.button(key);
    return IconButton(
      key: key,
      tooltip: strings.locatePlayingFolder,
      onPressed: () {
        _revealIn = route.last;
        browser.openPlayingFolder(route);
      },
      icon: const Icon(Symbols.my_location_rounded),
    );
  }

  @override
  void dispose() {
    _locator.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context);
    return DefaultTabController(
      length: LibrarySection.values.length,
      initialIndex: browser.section.index,
      child: ListenableBuilder(
        listenable: Listenable.merge([controller, browser]),
        builder: (context, _) {
          final data = controller.snapshot;
          final empty = data.tracks.isEmpty && data.sources.isEmpty;
          final blocked = const {
            'storage',
            'inUse',
            'schema',
          }.contains(controller.failure);
          final waiting = empty && controller.loading;
          final detail = browser.current != null;
          final loaded = !waiting && !(empty && blocked);
          _locator.select(
            browser.results.songs,
            loaded && !browser.loading && !browser.failed
                ? widget.playingSong
                : null,
          );
          final destination = _revealIn;
          if (destination != null && !browser.loading) {
            _revealIn = null;
            if (identical(browser.current, destination)) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted && identical(browser.current, destination)) {
                  _locator.reveal();
                }
              });
            }
          }
          return Padding(
            padding: const EdgeInsets.only(bottom: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LibraryHeader(
                  browser: browser,
                  sourceCount: data.sources.length,
                  locateButton: _locateButton(s),
                  enabled: loaded && !empty,
                ),
                if (detail)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(
                      start: 12,
                      end: 16,
                    ),
                    child: CollectionHeader(
                      browser: browser,
                      onPlay: widget.playCollection,
                    ),
                  )
                else
                  const SizedBox(height: 12),
                Expanded(
                  child: Padding(
                    padding: waiting || browser.loading
                        ? const EdgeInsets.symmetric(horizontal: 24)
                        : ShizukuScrollBehavior.contentPadding(horizontal: 24),
                    child: ScrollTooltipDismissal(
                      child: waiting || browser.loading
                          ? const Center(child: CircularProgressIndicator())
                          : !loaded || browser.failed
                          ? _error(context, s)
                          : _body(context, s, data),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _error(BuildContext context, AppLocalizations s) => Center(
    child: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            switch (controller.failure) {
              'inUse' => s.libraryInUse,
              'schema' => s.newerLibrarySchema,
              _ => s.libraryUnavailable,
            },
            style: Theme.of(context).textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          if (controller.failure != 'schema') ...[
            const SizedBox(height: 12),
            TextButton(
              onPressed: controller.isRetiring
                  ? null
                  : browser.failed
                  ? browser.retry
                  : controller.retry,
              child: Text(s.retry),
            ),
          ],
        ],
      ),
    ),
  );

  Widget _body(BuildContext context, AppLocalizations s, LibrarySnapshot data) {
    final current = browser.current;
    final results = browser.results;
    final search = browser.searching && current == null;
    if (!search &&
        current == null &&
        browser.section == LibrarySection.folders) {
      final busy =
          widget.selectingFolder ||
          !controller.isReady ||
          controller.importing ||
          data.scanning;
      final sources = [...data.sources]
        ..sort((a, b) {
          final cmp = p.windows
              .basename(a.path)
              .toLowerCase()
              .compareTo(p.windows.basename(b.path).toLowerCase());
          return browser.sort.descending ? -cmp : cmp;
        });
      return LibrarySourcesView(
        snapshot: data,
        sources: sources,
        onOpen: (source) => browser.open(
          LibraryGroup(
            folderKey(source.id, source.path),
            p.windows.basename(source.path),
          ),
        ),
        onRescan: busy ? null : controller.importFolder,
        onRemove: busy ? null : controller.removeSource,
        onLocate: busy ? null : widget.onLocate,
        onClean: busy ? null : (id) => _clean(context, id),
        onViewIssues: (source) => showScanIssues(context, controller, source),
      );
    }
    if (results.empty) {
      final folder = current?.key.section == LibrarySection.folders;
      return LibraryEmptyState(
        icon: search
            ? Symbols.search_off_rounded
            : folder
            ? Symbols.folder_rounded
            : Symbols.library_music_rounded,
        title: search
            ? s.emptySearch
            : folder
            ? s.emptyFolder
            : s.emptyLibrary,
        description: search
            ? s.trySearch
            : folder
            ? s.emptyFolderHint
            : s.emptyLibraryHint,
      );
    }

    final tracks = results.songs;
    return LibrarySongsView(
      locator: _locator,
      controller: controller,
      listKey: search
          ? ValueKey(browser.text)
          : current != null
          ? PageStorageKey(current.key)
          : PageStorageKey('library-${browser.section.name}'),
      tracks: tracks,
      playTrack: widget.playCollection == null
          ? null
          : (track) => widget.playCollection!((
              tracks: tracks,
              selected: track,
              shuffle: null,
            )),
      playNext: widget.playNext,
      addToQueue: widget.addToQueue,
      prefix: [
        if (search)
          ..._searchGroups(context, s, results)
        else if (results.groups.isNotEmpty) ...[
          GroupSliver(groups: results.groups, onOpen: browser.open),
          if (tracks.isNotEmpty)
            const SliverToBoxAdapter(child: SizedBox(height: 12)),
        ],
      ],
    );
  }

  List<Widget> _searchGroups(
    BuildContext context,
    AppLocalizations s,
    LibraryResults results,
  ) {
    final slivers = <Widget>[];
    for (final section in LibrarySection.values.where(
      (v) => v != LibrarySection.songs,
    )) {
      final groups = results.groups
          .where((g) => g.key.section == section)
          .toList();
      if (groups.isEmpty) continue;
      final collapsed =
          groups.length > 3 && !browser.expandedSections.contains(section);
      slivers.add(
        _label(
          context,
          sectionName(s, section),
          more: collapsed
              ? TextButton(
                  onPressed: () => browser.expand(section),
                  child: Text(s.libraryAllGroups),
                )
              : null,
        ),
      );
      slivers.add(
        GroupSliver(
          groups: collapsed ? groups.take(3).toList() : groups,
          onOpen: browser.open,
        ),
      );
    }
    if (results.songs.isNotEmpty) slivers.add(_label(context, s.songs));
    return slivers;
  }

  Widget _label(BuildContext context, String label, {Widget? more}) =>
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              ?more,
            ],
          ),
        ),
      );

  Future<void> _clean(BuildContext context, int id) async {
    final s = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.cleanMissing),
        content: Text(s.confirmClean),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(s.libraryCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(s.libraryClean),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) await controller.cleanMissing(id);
  }
}
