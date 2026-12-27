import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../../../app/presentation/panel_header.dart';
import '../../../../app/presentation/scroll_tooltip_dismissal.dart';
import '../../../../app/presentation/shizuku_loading.dart';
import '../../../../app/presentation/shizuku_scroll_behavior.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/browsing/library_browser.dart';
import '../../application/library_controller.dart';
import '../../application/library_failure.dart';
import '../../domain/library_browse.dart';
import '../../domain/library_snapshot.dart';
import '../dialogs/scan_issues_dialog.dart';
import '../motion/browse_motion.dart';
import '../motion/collection_grid_motion.dart';
import '../widgets/album_record.dart';
import '../widgets/collection_header.dart';
import '../widgets/library_empty_state.dart';
import '../widgets/library_groups.dart';
import '../widgets/library_header.dart';
import '../widgets/library_songs_view.dart';
import '../widgets/library_sources_view.dart';
import '../widgets/song_selection.dart';

class LibraryPage extends StatefulWidget {
  const LibraryPage({
    required this.controller,
    required this.browser,
    required this.onLocate,
    this.selectingFolder = false,
    this.playCollection,
    this.playingSong,
    super.key,
  });

  final LibraryController controller;
  final LibraryTrackReference? playingSong;
  final LibraryBrowser browser;
  final ValueChanged<int> onLocate;
  final bool selectingFolder;
  final ValueChanged<LibrarySelection>? playCollection;

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  final _locators = <LibrarySection, LibrarySongLocator>{};
  LibrarySongLocator get _locator =>
      _locators.putIfAbsent(browser.section, LibrarySongLocator.new);
  LibraryGroup? _revealIn;
  bool _showRecord = true;
  CollectionKey? _recordKey;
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
    for (final locator in _locators.values) {
      locator.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([controller, browser]),
      builder: (context, _) {
        final data = controller.snapshot;
        final empty = data.tracks.isEmpty && data.sources.isEmpty;
        final blocked = controller.blocked;
        final waiting = empty && controller.loading;
        final detail = browser.current?.key.section;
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
        final tabbed =
            !browser.searching &&
            browser.destination == BrowseDestination.library;
        final index = LibraryHeader.tabs.indexOf(browser.section);
        Widget content(Widget body) =>
            tabbed ? BrowsePanes(index: index, child: body) : body;
        final albums = tabbed && browser.section == LibrarySection.albums;
        final shelf = albums || detail == LibrarySection.albums
            ? browser.albumShelf
            : const <LibraryGroup>[];
        final showRecord =
            shelf.isNotEmpty &&
            (detail == LibrarySection.albums ||
                albums && _showRecord && shelf.length > 1);
        final kind = browser.results.groups.firstOrNull?.key.section;
        final grid =
            browser.results.songs.isEmpty &&
            (kind == LibrarySection.albums || kind == LibrarySection.folders);
        final page = SongSelection(
          inlineToolbar: detail != null,
          scope: (
            browser.destination,
            browser.section,
            browser.text,
            browser.searchType,
            browser.searching ? browser.searchScope?.key : null,
            browser.current?.key,
          ),
          tracks: browser.failed ? const [] : browser.results.songs,
          loading: browser.loading,
          builder: (selection, toolbar) => Padding(
            padding: const EdgeInsets.only(bottom: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                BrowseSwap(
                  identity: toolbar != null && detail == null,
                  child: toolbar != null && detail == null
                      ? toolbar
                      : LibraryHeader(
                          browser: browser,
                          locateButton: _locateButton(s),
                          showRecord: _showRecord,
                          toggleRecord:
                              albums && detail == null && shelf.length > 1
                              ? () => setState(() => _showRecord = !_showRecord)
                              : null,
                          enabled: loaded && !empty,
                        ),
                ),
                if (detail != null && !showRecord)
                  SizedBox(
                    height: PanelHeader.extent,
                    child: BrowseSwap(
                      identity: toolbar != null,
                      alignment: Alignment.center,
                      child:
                          toolbar ??
                          Padding(
                            padding: const EdgeInsetsDirectional.only(
                              start: 12,
                              end: 16,
                            ),
                            child: CollectionHeader(
                              browser: browser,
                              onPlay: widget.playCollection,
                            ),
                          ),
                    ),
                  )
                else
                  const SizedBox(height: 12),
                Expanded(
                  child: content(
                    BrowseTransition(
                      key: ValueKey((browser.destination, browser.section)),
                      location: showRecord
                          ? LibrarySection.albums
                          : browser.current?.key,
                      depth: browser.path.length,
                      search: browser.searching
                          ? (
                              browser.text,
                              browser.searchType,
                              browser.searchScope?.key,
                            )
                          : null,
                      loading: browser.loading,
                      child: Padding(
                        padding: showRecord
                            ? const EdgeInsetsDirectional.only(start: 18)
                            : waiting || browser.loading
                            ? const EdgeInsets.symmetric(horizontal: 24)
                            : ShizukuScrollBehavior.contentPadding(
                                horizontal: grid ? 16 : 12,
                                // The cover has 8 dp of its own inset. Match
                                // the 12 dp leading above the first row of text.
                                top: grid && detail == null ? 4 : 0,
                              ),
                        child: ScrollTooltipDismissal(
                          child: waiting || browser.loading
                              ? const ShizukuLoading()
                              : !loaded || browser.failed
                              ? _error(context, s)
                              : showRecord
                              ? _records(
                                  context,
                                  s,
                                  data,
                                  selection,
                                  toolbar,
                                  shelf,
                                )
                              : _body(context, s, data, selection),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
        if (!tabbed) return page;
        return DefaultTabController(
          initialIndex: index,
          length: LibraryHeader.tabs.length,
          animationDuration:
              MediaQuery.disableAnimationsOf(context) ||
                  MediaQuery.reduceMotionOf(context)
              ? Duration.zero
              : null,
          child: page,
        );
      },
    );
  }

  Widget _records(
    BuildContext context,
    AppLocalizations s,
    LibrarySnapshot data,
    SongSelectionState selection,
    Widget? toolbar,
    List<LibraryGroup> shelf,
  ) {
    final current = browser.current;
    final key = current?.key ?? _recordKey;
    final index = key == null
        ? 0
        : shelf.indexWhere((album) => album.key == key);
    // A rescan can remove the open album. Do not pair its empty track
    // list with another record or redirect playback to that record.
    final position = index < 0 ? 0 : index;
    final album = current != null && index < 0 ? current : shelf[position];
    final tracks = current == null
        ? browser.albumTracks(album.key)
        : browser.results.songs;
    void turn(int delta) {
      final next = shelf[(position + delta) % shelf.length];
      if (!browser.searching) setState(() => _recordKey = next.key);
      if (current != null) browser.changeAlbum(next);
    }

    void open(LibraryGroup group) {
      _recordKey = group.key;
      browser.open(group);
    }

    return AlbumRecord(
      album: album,
      tracks: tracks,
      position: position,
      total: shelf.length,
      onTurn: shelf.length > 1 && (current == null || index >= 0) ? turn : null,
      onOpen: current == null ? () => open(album) : null,
      child: BrowseTransition(
        location: current?.key,
        depth: current == null ? 0 : 1,
        child: current == null
            ? CustomScrollView(
                physics: GalleryScrollPhysics(),
                key: const PageStorageKey('album-neighbors'),
                primary: false,
                slivers: [
                  GroupSliver(
                    groups: shelf,
                    skipAlbum: position,
                    onOpen: (_, group) => open(group),
                  ),
                ],
              )
            : RecordTracks(
                tracks: tracks,
                selectionBar: toolbar,
                onBack: () => browser.backTo(0),
                child: _body(context, s, data, selection),
              ),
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
              LibraryFailure.inUse => s.libraryInUse,
              LibraryFailure.schema => s.newerLibrarySchema,
              _ => s.libraryUnavailable,
            },
            style: Theme.of(context).textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          if (controller.failure != LibraryFailure.schema) ...[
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

  Widget _body(
    BuildContext context,
    AppLocalizations s,
    LibrarySnapshot data,
    SongSelectionState selection,
  ) {
    final current = browser.current;
    final results = browser.results;
    final search = browser.searching && current == null;
    if (!search &&
        current == null &&
        browser.section == LibrarySection.folders) {
      final busy = widget.selectingFolder || !controller.canMutate;
      return LibrarySourcesView(
        sources: data.sources,
        groups: results.groups,
        onOpen: (source) => browser.open(
          LibraryGroup(
            folderKey(source.id, source.path),
            p.basename(source.path),
          ),
        ),
        onRescan: busy ? null : controller.importFolder,
        onRemove: busy ? null : controller.removeSource,
        onLocate: busy ? null : widget.onLocate,
        onClean: busy
            ? null
            : (source, kind, count) => _clean(context, source, kind, count),
        onViewIssues: (source) => showScanIssues(context, controller, source),
        onRetryIssues: busy
            ? null
            : (source) =>
                  showScanIssues(context, controller, source, retryAll: true),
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
    final play = widget.playCollection;
    return LibrarySongsView(
      physics: results.groups.isNotEmpty && tracks.isEmpty
          ? GalleryScrollPhysics()
          : null,
      locator: _locator,
      selection: selection,
      onAlbum:
          !browser.searching &&
              current == null &&
              browser.section == LibrarySection.songs
          ? (_, track) => browser.open(
              LibraryGroup(albumKey(track.album, track.path), track.album),
            )
          : null,
      listKey: browser.searching
          ? ValueKey((
              browser.text,
              browser.searchType,
              browser.searchScope?.key,
              current?.key,
            ))
          : current != null
          ? PageStorageKey(current.key)
          : PageStorageKey('library-${browser.section.name}'),
      tracks: tracks,
      playTrack: play == null
          ? null
          : (track) => play(
              results.select(
                track,
                origin:
                    current?.title ?? (search ? s.searchResults : s.library),
              ),
            ),
      prefix: [
        if (results.groups.isNotEmpty && tracks.isEmpty)
          GroupSliver(
            groups: results.groups,
            onOpen: (_, group) => browser.open(group),
          ),
      ],
    );
  }

  Future<void> _clean(
    BuildContext context,
    SourceSummary source,
    SourceCleanup kind,
    int count,
  ) async {
    final folder = p.basename(source.path);
    final missing = kind == SourceCleanup.missing;
    final s = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(missing ? s.cleanMissing : s.cleanUnplayable),
        constraints: const BoxConstraints(maxWidth: 488),
        scrollable: true,
        content: Text(
          missing
              ? s.confirmClean(folder, count)
              : s.confirmCleanUnplayable(folder, count),
        ),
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
    if (confirmed == true && context.mounted) {
      await controller.cleanIssues(source, kind, count);
    }
  }
}
