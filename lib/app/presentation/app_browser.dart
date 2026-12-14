import 'package:material_ui/material_ui.dart';

import '../../features/library/application/library_controller.dart';
import '../../features/library/application/library_browser.dart';
import '../../features/library/domain/library_browse.dart';
import '../../features/library/presentation/favorites_page.dart';
import '../../features/library/presentation/home_page.dart';
import '../../features/library/presentation/playlist_actions.dart';
import '../../features/library/presentation/playlist_page.dart';
import '../../features/library/presentation/song_actions.dart';
import '../../features/playback/application/playback_session.dart';
import '../../features/library/presentation/library_page.dart';
import '../../features/library/presentation/library_search_bar.dart';
import '../../features/library/presentation/library_feedback.dart';
import '../../features/settings/application/theme_controller.dart';
import '../../features/settings/presentation/settings_page.dart';
import '../window/window_app_bar.dart';
import 'app_navigation.dart';
import 'app_notifications.dart';
import 'shizuku_layout.dart';
import 'song_information.dart';
import 'supporting_layout.dart';

class AppBrowser extends StatefulWidget {
  const AppBrowser({
    required this.library,
    required this.selectFolder,
    this.playCollection,
    this.playingSong,
    this.sortStore,
    this.session,
    this.enqueue,
    this.supportingPanel,
    this.onCloseSupportingPanel,
    this.footer,
    this.theme,
    this.nativeRegions = true,
    super.key,
  });

  final LibraryController library;
  final LibraryTrackReference? playingSong;
  final ThemeController? theme;
  final Future<String?> Function() selectFolder;
  final ValueChanged<LibrarySelection>? playCollection;
  final LibrarySortStore? sortStore;
  final Widget? footer;
  final Widget? supportingPanel;
  final VoidCallback? onCloseSupportingPanel;
  final PlaybackSession? session;
  final EnqueueSongs? enqueue;
  final bool nativeRegions;

  @override
  State<AppBrowser> createState() => _AppBrowserState();
}

class _AppBrowserState extends State<AppBrowser> {
  bool _settings = false;
  bool _picking = false;
  final _importFocus = FocusNode();
  final _menuFocus = FocusNode();
  late final LibraryBrowser _browser = LibraryBrowser(
    widget.library,
    widget.sortStore,
  );
  late final _search = TextEditingController()..addListener(_updateSearch);

  late AppNavigationLayout _navigation;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _navigation = AppNavigationLayout.of(context);
  }

  void _updateSearch() {
    // A Windows IME can insert separators into the pre-edit string.
    // Committing may change only the composing range, leaving the text intact.
    final value = _search.value;
    if (!value.isComposingRangeValid || value.composing.isCollapsed) {
      _browser.search(value.text);
    }
  }

  void _navigate(int index) {
    final destination = BrowseDestination.values[index];
    if (destination != _browser.destination) {
      _browser.navigate(destination);
      _search.clear();
    }
    setState(() => _settings = false);
  }

  Future<void> _import() => _pickFolder(null);

  Future<void> _pickFolder(int? sourceId) async {
    if (_picking) return;
    setState(() => _picking = true);
    var cancelled = true;
    try {
      final path = await widget.selectFolder();
      cancelled = path == null;
      if (mounted && path != null) {
        if (sourceId == null) {
          await widget.library.importFolder(path);
        } else {
          await widget.library.relocateSource(sourceId, path);
        }
      }
    } catch (_) {
      if (mounted) widget.library.selectionFailed();
    } finally {
      if (mounted) {
        setState(() => _picking = false);
        if (cancelled && sourceId == null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _importFocus.requestFocus();
          });
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.library,
    builder: (context, _) {
      final library = widget.library;
      final busy = _picking || !library.canMutate;
      return LibraryFeedback(
        onImport: _import,
        controller: library,
        child: LayoutBuilder(
          builder: (context, constraints) => Row(
            children: [
              AppNavigation(
                layout: _navigation,
                wide: constraints.maxWidth >= 1000,
                nativeRegions: widget.nativeRegions,
                menuFocus: _menuFocus,
                importFocus: _importFocus,
                selectedIndex: _settings ? null : _browser.destination.index,
                onDestinationSelected: _navigate,
                onImport: busy ? null : _import,
                onSettings: () {
                  if (_settings) return;
                  _browser.resetSearch();
                  _search.clear();
                  setState(() => _settings = true);
                },
              ),
              Expanded(
                child: Column(
                  children: [
                    WindowAppBar(
                      browser: (
                        width: constraints.maxWidth,
                        railWidth: _navigation.expandedWidth,
                      ),
                      nativeRegions: widget.nativeRegions,
                      search: _settings
                          ? null
                          : LibrarySearchBar(
                              controller: _search,
                              browser: _browser,
                            ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(0, 0, 16, 12),
                        child: SupportingLayout(
                          breakpointConstraints: BoxConstraints(
                            minWidth:
                                (constraints.maxWidth -
                                        _navigation.expandedWidth -
                                        16)
                                    .clamp(0.0, double.infinity),
                            maxWidth:
                                (constraints.maxWidth -
                                        navigationRailWidth -
                                        16)
                                    .clamp(0.0, double.infinity),
                          ),
                          panel: widget.supportingPanel,
                          onDismissOverlay: widget.onCloseSupportingPanel,
                          child: AppNotificationAnchor(
                            active: widget.footer == null,
                            above: false,
                            child: Card.filled(
                              clipBehavior: Clip.antiAlias,
                              margin: EdgeInsets.zero,
                              color: Theme.of(context)
                                  .colorScheme
                                  .surfaceBright,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(28),
                              ),
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  Visibility(
                                    visible: !_settings,
                                    maintainState: true,
                                    child: _contents(),
                                  ),
                                  if (_settings)
                                    SettingsPage(theme: widget.theme),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (widget.footer case final footer?)
                      Padding(
                        padding: const EdgeInsets.only(right: 16, bottom: 16),
                        child: footer,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    },
  );

  Widget _contents() => SongActions(
    library: widget.library,
    current: widget.playingSong,
    playback: widget.session?.playback,
    play: widget.playCollection,
    enqueue: widget.enqueue,
    addToPlaylist: choosePlaylist,
    edit: widget.library.tagStore == null ? null : SongInformation.editSelected,
    child: ListenableBuilder(
      listenable: _browser,
      child: LibraryPage(
        controller: widget.library,
        playingSong: widget.playingSong,
        selectingFolder: _picking,
        browser: _browser,
        onLocate: _pickFolder,
        playCollection: widget.playCollection,
      ),
      builder: (context, library) {
        final destination = _browser.destination;
        if (!destination.personal || widget.library.blocked) return library!;
        final page = switch (destination) {
          BrowseDestination.home => HomePage(session: widget.session),
          BrowseDestination.favorites => const FavoritesPage(),
          BrowseDestination.playlists => const PlaylistPage(),
          _ => throw StateError('Expected a personal page'),
        };
        return Stack(
          fit: StackFit.expand,
          children: [
            Visibility(
              visible: !_browser.searching,
              maintainState: true,
              child: page,
            ),
            if (_browser.searching) library!,
          ],
        );
      },
    ),
  );

  @override
  void dispose() {
    _importFocus.dispose();
    _menuFocus.dispose();
    _search.dispose();
    _browser.dispose();
    super.dispose();
  }
}
