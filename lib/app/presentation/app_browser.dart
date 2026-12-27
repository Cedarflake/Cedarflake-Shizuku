import 'package:material_ui/material_ui.dart';

import '../../features/library/application/library_controller.dart';
import '../../features/library/application/browsing/library_browser.dart';
import '../../features/library/domain/library_browse.dart';
import '../../features/library/presentation/motion/browse_motion.dart';
import '../../features/library/presentation/motion/collection_route.dart';
import '../../features/library/presentation/pages/favorites_page.dart';
import '../../features/library/presentation/pages/home_page.dart';
import '../../features/library/presentation/dialogs/playlist_actions.dart';
import '../../features/library/presentation/pages/playlist_page.dart';
import '../../features/library/presentation/widgets/song_actions.dart';
import '../../features/playback/application/playback_session.dart';
import '../../features/library/presentation/pages/library_page.dart';
import '../../features/library/presentation/widgets/library_search_bar.dart';
import '../../features/library/presentation/widgets/library_feedback.dart';
import '../../features/settings/application/theme_controller.dart';
import '../../features/settings/presentation/settings_page.dart';
import '../window/window_app_bar.dart';
import 'app_navigation.dart';
import 'app_notifications.dart';
import 'desktop_settings_section.dart';
import 'shizuku_layout.dart';
import 'shizuku_loading.dart';
import 'song_information.dart';
import 'supporting_layout.dart';

class AppBrowser extends StatefulWidget {
  const AppBrowser({
    required this.library,
    required this.selectFolder,
    this.playCollection,
    this.playingSong,
    this.createBrowser,
    this.session,
    this.enqueue,
    this.supportingPanel,
    this.onCloseSupportingPanel,
    this.openNowPlaying,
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
  final LibraryBrowserFactory? createBrowser;
  final Widget? footer;
  final Widget? supportingPanel;
  final VoidCallback? onCloseSupportingPanel;
  final VoidCallback? openNowPlaying;
  final PlaybackSession? session;
  final EnqueueSongs? enqueue;
  final bool nativeRegions;

  @override
  State<AppBrowser> createState() => _AppBrowserState();
}

class _AppBrowserState extends State<AppBrowser>
    with SingleTickerProviderStateMixin {
  // Swap at the transparent point. Only one page owns the browser and its shortcuts.
  late final _navigationMotion = AnimationController(
    vsync: this,
    duration: Durations.medium2,
    value: 1,
  )..addListener(_commitDestination);
  late final _opacity = _navigationMotion.drive(
    TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(
          begin: 1.0,
          end: 0.0,
        ).chain(CurveTween(curve: Easing.standardAccelerate)),
        weight: 1,
      ),
      TweenSequenceItem(
        tween: Tween(
          begin: 0.0,
          end: 1.0,
        ).chain(CurveTween(curve: Easing.standardDecelerate)),
        weight: 2,
      ),
    ]),
  );
  // The rail responds to the tap immediately. The page follows at the
  // transparent point, without rebuilding the rest of the window.
  late final _railSelection = ValueNotifier<BrowseDestination?>(
    _browser.destination,
  );
  final _leaving = ValueNotifier(false);

  bool _settings = false;
  bool _picking = false;
  final _importFocus = FocusNode();
  final _menuFocus = FocusNode();
  late final _browser =
      widget.createBrowser?.call(widget.library) ??
      LibraryBrowser(widget.library, null);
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

  void _navigate(BrowseDestination? destination) {
    if (destination == _railSelection.value) return;
    _railSelection.value = destination;
    if (MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.reduceMotionOf(context)) {
      _leaving.value = false;
      _navigationMotion.value = 1;
      _showSelection();
      return;
    }
    if (_leaving.value) return;
    _leaving.value = true;
    _navigationMotion.forward(from: (1 - _opacity.value) / 3);
  }

  void _commitDestination() {
    if (!_leaving.value || _navigationMotion.value < 1 / 3) return;
    _leaving.value = false;
    _showSelection();
  }

  void _showSelection() {
    final destination = _railSelection.value;
    if (destination == null) {
      _browser.resetSearch();
      _search.clear();
    } else if (destination != _browser.destination) {
      _browser.navigate(destination);
      _search.clear();
    }
    final settings = destination == null;
    if (_settings != settings) setState(() => _settings = settings);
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
      final contents = _contents();
      Widget rail(bool wide) => ValueListenableBuilder(
        valueListenable: _railSelection,
        builder: (context, selection, _) => AppNavigation(
          layout: _navigation,
          wide: wide,
          nativeRegions: widget.nativeRegions,
          menuFocus: _menuFocus,
          importFocus: _importFocus,
          selectedIndex: selection?.index,
          onDestinationSelected: (index) =>
              _navigate(BrowseDestination.values[index]),
          onImport: busy ? null : _import,
          onSettings: () => _navigate(null),
        ),
      );
      late final wideRail = rail(true);
      late final narrowRail = rail(false);
      return LibraryFeedback(
        onImport: _import,
        controller: library,
        child: LayoutBuilder(
          builder: (context, constraints) => Row(
            children: [
              constraints.maxWidth >= 1000 ? wideRail : narrowRail,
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
                              child: ValueListenableBuilder(
                                valueListenable: _leaving,
                                // IgnorePointer alone can regroup a row into new
                                // semantics nodes just before its page goes away.
                                builder: (context, leaving, child) =>
                                    ExcludeSemantics(
                                      excluding: leaving,
                                      child: IgnorePointer(
                                        ignoring: leaving,
                                        child: child,
                                      ),
                                    ),
                                child: FadeTransition(
                                  opacity: _opacity,
                                  alwaysIncludeSemantics: true,
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      Visibility(
                                        visible: !_settings,
                                        maintainState: true,
                                        child: contents,
                                      ),
                                      if (_settings)
                                        SettingsPage(
                                          audio: widget.session?.playback.audio,
                                          theme: widget.theme,
                                          behavior:
                                              DesktopSettingsScope.behavior(
                                                context,
                                              ),
                                        ),
                                    ],
                                  ),
                                ),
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
    session: widget.session,
    play: widget.playCollection,
    enqueue: widget.enqueue,
    addToPlaylist: choosePlaylist,
    edit: widget.library.tags == null ? null : SongInformation.editSelected,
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
        if (widget.library.loading && widget.library.snapshot.tracks.isEmpty) {
          return const ShizukuLoading();
        }
        final page = switch (destination) {
          BrowseDestination.home => HomePage(
            session: widget.session,
            openNowPlaying: widget.openNowPlaying,
          ),
          BrowseDestination.favorites => FavoritesPage(onGenre: _browser.open),
          BrowseDestination.playlists => PlaylistPage(session: widget.session),
          _ => throw StateError('Expected a personal page'),
        };
        final linked = !_browser.searching ? _browser.current?.key : null;
        final showLibrary = _browser.searching || linked != null;
        final contents = Stack(
          fit: StackFit.expand,
          children: [
            Visibility(
              visible: !showLibrary,
              maintainState: true,
              child: CollectionNavigator(
                key: ValueKey(destination),
                page: page,
              ),
            ),
            if (showLibrary) library!,
          ],
        );
        if (destination != BrowseDestination.favorites) return contents;
        return BrowseTransition(
          location: linked,
          depth: linked == null ? 0 : 1,
          child: contents,
        );
      },
    ),
  );

  @override
  void dispose() {
    _navigationMotion.dispose();
    _railSelection.dispose();
    _leaving.dispose();
    _importFocus.dispose();
    _menuFocus.dispose();
    _search.dispose();
    _browser.dispose();
    super.dispose();
  }
}
