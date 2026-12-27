import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../features/library/application/library_controller.dart';
import '../../features/library/application/browsing/song_file_reader.dart';
import '../../features/library/application/browsing/library_browser.dart';
import '../../features/library/presentation/dialogs/playlist_actions.dart';
import '../../features/library/presentation/widgets/song_favorite_button.dart';
import '../../features/playback/application/playback_session.dart';
import '../../features/playback/application/listening/listening_controller.dart';
import '../../features/playback/application/timing/playback_tempo.dart';
import '../../features/playback/application/timing/wave_sync_controller.dart';
import '../../features/playback/presentation/widgets/wave_sync_scope.dart';
import '../../features/playback/presentation/pages/playback_workspace.dart';
import '../../features/settings/application/theme_controller.dart';
import '../../features/settings/domain/app_theme_mode.dart';
import '../../features/settings/presentation/appearance_scope.dart';
import '../../features/settings/presentation/update_settings.dart';
import '../../features/settings/presentation/wave_sync_reminder.dart';
import '../library_playback.dart';
import '../window/window_controller.dart';
import '../window/window_frame.dart';
import 'app_browser.dart';
import 'app_notifications.dart';
import 'explorer_actions.dart';
import 'input_focus_policy.dart';
import 'shizuku_licenses.dart';
import 'shizuku_scroll_behavior.dart';
import 'shizuku_theme.dart';
import 'song_information.dart';

class ShizukuApp extends StatelessWidget {
  const ShizukuApp({
    required this.window,
    this.nativeRegions = true,
    required this.explorer,
    required this.readSongFile,
    this.library,
    this.createBrowser,
    this.selectFolder,
    this.session,
    this.listening,
    this.tempo,
    this.waveSync,
    this.theme,
    this.locale,
    this.accentColor,
    this.navigatorKey,
    super.key,
  });

  final WindowController window;
  final GlobalKey<NavigatorState>? navigatorKey;
  final OpenInExplorer explorer;
  final ReadSongFile readSongFile;
  final bool nativeRegions;
  final LibraryController? library;
  final LibraryBrowserFactory? createBrowser;
  final Future<String?> Function()? selectFolder;
  final PlaybackSession? session;
  final ListeningController? listening;
  final PlaybackTempo? tempo;
  final ThemeController? theme;
  final WaveSyncController? waveSync;
  final ValueListenable<Color>? accentColor;
  final ValueListenable<Locale>? locale;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([theme, locale, accentColor]),
    builder: (context, _) =>
        _buildApp(context, switch (theme?.mode ?? AppThemeMode.system) {
          AppThemeMode.system => ThemeMode.system,
          AppThemeMode.light => ThemeMode.light,
          AppThemeMode.dark => ThemeMode.dark,
        }),
  );

  Widget _buildApp(BuildContext context, ThemeMode mode) {
    final appearance = AppearanceScope.of(context);
    final reduced = appearance?.reduceMotion ?? false;
    return MaterialApp(
      navigatorKey: navigatorKey,
      debugShowCheckedModeBanner: false,
      scrollBehavior: const ShizukuScrollBehavior(),
      onGenerateTitle: (context) => AppLocalizations.of(context).appName,
      locale: locale?.value,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      theme: shizukuTheme(
        Brightness.light,
        seedColor: accentColor?.value,
        accent: appearance?.accent,
        locale: locale?.value,
        fontFamily: appearance?.fontFamily,
      ),
      darkTheme: shizukuTheme(
        Brightness.dark,
        seedColor: accentColor?.value,
        accent: appearance?.accent,
        locale: locale?.value,
        fontFamily: appearance?.fontFamily,
      ),
      themeMode: mode,
      themeAnimationDuration: reduced ? Duration.zero : kThemeAnimationDuration,
      builder: (context, child) => MediaQuery(
        data: reduced
            ? MediaQuery.of(context)
                  .copyWith(reduceMotion: true, disableAnimations: true)
            : MediaQuery.of(context),
        child: WaveSyncScope(
          notifier: waveSync,
          child: ExplorerActions(
            open: explorer,
            trackPath: (id) => library?.trackById(id)?.path,
            child: SongInformation(
              readFile: readSongFile,
              library: library,
              onEdited: (edited) =>
                  refreshEditedTracks(library!, session, edited),
              child: InputFocusPolicy(child: child!),
            ),
          ),
        ),
      ),
      home: _ApplicationShell(
        window: window,
        nativeRegions: nativeRegions,
        library: library,
        createBrowser: createBrowser,
        selectFolder: selectFolder,
        session: session,
        listening: listening,
        tempo: tempo,
        theme: theme,
      ),
    );
  }
}

class _ApplicationShell extends StatelessWidget {
  const _ApplicationShell({
    required this.window,
    required this.nativeRegions,
    this.library,
    this.createBrowser,
    this.selectFolder,
    this.session,
    this.listening,
    this.tempo,
    this.theme,
  });
  final WindowController window;
  final bool nativeRegions;
  final LibraryController? library;
  final LibraryBrowserFactory? createBrowser;
  final Future<String?> Function()? selectFolder;
  final PlaybackSession? session;
  final ListeningController? listening;
  final PlaybackTempo? tempo;
  final ThemeController? theme;

  @override
  Widget build(BuildContext context) {
    return AppNotifications(
      child: Scaffold(
        body: WindowFrame(
          controller: window,
          nativeRegions: nativeRegions,
          child: _windowContent(),
        ),
      ),
    );
  }

  Widget _windowContent() {
    final hasLibrary = library != null && selectFolder != null;
    Widget home(BuildContext context) => hasLibrary
        ? _CloseFeedback(
            window: window,
            child: UpdateReminder(
              child: WaveSyncReminder(child: _libraryContent()),
            ),
          )
        : _foundationContent(context);

    // PlaybackWorkspace already owns the full-window navigator during playback.
    if (hasLibrary && session != null) return Builder(builder: home);
    return Navigator(
      routeTraversalEdgeBehavior: TraversalEdgeBehavior.parentScope,
      onGenerateRoute: (settings) =>
          MaterialPageRoute<void>(settings: settings, builder: home),
    );
  }

  Widget _libraryContent() {
    Widget page(
      Widget? footer,
      Widget? supportingPanel,
      VoidCallback? onCloseSupportingPanel,
      VoidCallback? openNowPlaying,
    ) => AppBrowser(
      library: library!,
      playingSong: switch (session?.playback.snapshot.track) {
        null => null,
        final track => (id: track.id, path: track.path),
      },
      createBrowser: createBrowser,
      theme: theme,
      selectFolder: selectFolder!,
      footer: footer,
      supportingPanel: supportingPanel,
      onCloseSupportingPanel: onCloseSupportingPanel,
      openNowPlaying: openNowPlaying,
      nativeRegions: nativeRegions,
      playCollection: session == null
          ? null
          : (selection) => session!.playCollection(
              () => readPlaybackTracks(library!, selection),
              selected: libraryPlaybackTrack(selection.selected),
              shuffle: selection.shuffle,
              origin: selection.origin,
              source: selection.source,
            ),
      session: session,
      enqueue: session == null
          ? null
          : (tracks, {required next}) => session!.enqueue(
              tracks
                  .where((track) => track.playable)
                  .map(libraryPlaybackTrack)
                  .toList(),
              next: next,
            ),
    );
    return session == null
        ? page(null, null, null, null)
        : PlaybackWorkspace(
            session: session!,
            addToPlaylist: (context, tracks) =>
                chooseQueuePlaylist(context, library!, [
                  for (final track in tracks)
                    (
                      id: track.id,
                      path: track.path,
                      expectedFileKey: track.identity?.fileKey,
                    ),
                ]),
            favoriteButton: PlayingSongFavorite(
              library: library!,
              playback: session!.playback,
            ),
            listening: listening,
            tempo: tempo,
            browserBuilder: (footer, panel, closePanel, openPlayer) =>
                ListenableBuilder(
                  listenable: session!,
                  builder: (context, _) =>
                      page(footer, panel, closePanel, openPlayer),
                ),
            nativeRegions: nativeRegions,
          );
  }

  Widget _foundationContent(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Padding(
            padding: ShizukuScrollBehavior.contentPadding(
              horizontal: 32,
              top: 32,
              bottom: 32,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(strings.appName, style: theme.textTheme.displaySmall),
                const SizedBox(height: 12),
                Text(strings.appDescription, style: theme.textTheme.bodyLarge),
                const SizedBox(height: 28),
                TextButton(
                  key: const ValueKey('open-source-licenses'),
                  onPressed: () => showShizukuLicenses(context),
                  child: Text(strings.openSourceLicenses),
                ),
                ListenableBuilder(
                  listenable: window,
                  builder: (context, _) => window.closeFailed
                      ? Padding(
                          padding: const EdgeInsets.only(top: 16),
                          child: Column(
                            children: [
                              Text(strings.closeFailed),
                              TextButton(
                                onPressed: window.requestClose,
                                child: Text(strings.retry),
                              ),
                            ],
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CloseFeedback extends StatefulWidget {
  const _CloseFeedback({required this.window, required this.child});
  final WindowController window;
  final Widget child;
  @override
  State<_CloseFeedback> createState() => _CloseFeedbackState();
}

class _CloseFeedbackState extends State<_CloseFeedback> {
  AppNotice? _notice;
  @override
  void initState() {
    super.initState();
    widget.window.addListener(_changed);
  }

  @override
  void didUpdateWidget(_CloseFeedback oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.window != widget.window) {
      oldWidget.window.removeListener(_changed);
      widget.window.addListener(_changed);
      _changed();
    }
  }

  void _changed() {
    if (!widget.window.closeFailed) {
      _notice?.close();
      _notice = null;
      return;
    }
    if (_notice != null) return;
    final notifications = AppNotifications.of(context);
    final s = AppLocalizations.of(context);
    _notice = notifications.show(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        persist: true,
        dismissDirection: DismissDirection.none,
        hitTestBehavior: HitTestBehavior.deferToChild,
        content: Text(s.closeFailed),
        action: SnackBarAction(
          label: s.retry,
          onPressed: widget.window.requestClose,
        ),
      ),
      kind: AppNoticeKind.ongoing,
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
  @override
  void dispose() {
    widget.window.removeListener(_changed);
    _notice?.close();
    super.dispose();
  }
}
