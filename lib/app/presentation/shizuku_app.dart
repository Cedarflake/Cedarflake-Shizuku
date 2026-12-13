import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../features/library/application/library_controller.dart';
import '../../features/playback/application/playback_session.dart';
import '../../features/playback/application/listening_controller.dart';
import '../../features/playback/application/playback_tempo.dart';
import '../../features/playback/application/wave_sync_controller.dart';
import '../../features/playback/presentation/wave_sync_scope.dart';
import '../../features/playback/domain/playback_queue.dart';
import '../../features/library/domain/library_snapshot.dart';
import '../../features/playback/domain/playback_state.dart';
import '../../features/playback/presentation/playback_workspace.dart';
import '../../features/settings/application/theme_controller.dart';
import '../../features/settings/domain/app_theme_mode.dart';
import '../window/window_controller.dart';
import '../window/window_frame.dart';
import 'app_browser.dart';
import 'app_notifications.dart';
import 'input_focus_policy.dart';
import 'shizuku_scroll_behavior.dart';
import 'shizuku_theme.dart';

class ShizukuApp extends StatelessWidget {
  const ShizukuApp({
    required this.window,
    this.nativeRegions = true,
    this.library,
    this.selectFolder,
    this.session,
    this.listening,
    this.tempo,
    this.waveSync,
    this.theme,
    this.accentColor,
    super.key,
  });

  final WindowController window;
  final bool nativeRegions;
  final LibraryController? library;
  final Future<String?> Function()? selectFolder;
  final PlaybackSession? session;
  final ListeningController? listening;
  final PlaybackTempo? tempo;
  final ThemeController? theme;
  final WaveSyncController? waveSync;
  final ValueListenable<Color>? accentColor;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([theme, accentColor]),
    builder: (context, _) =>
        _buildApp(switch (theme?.mode ?? AppThemeMode.system) {
          AppThemeMode.system => ThemeMode.system,
          AppThemeMode.light => ThemeMode.light,
          AppThemeMode.dark => ThemeMode.dark,
        }),
  );

  Widget _buildApp(ThemeMode mode) => MaterialApp(
    debugShowCheckedModeBanner: false,
    scrollBehavior: const ShizukuScrollBehavior(),
    onGenerateTitle: (context) => AppLocalizations.of(context).appName,
    locale: const Locale('zh'),
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: const [
      AppLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    theme: shizukuTheme(Brightness.light, seedColor: accentColor?.value),
    darkTheme: shizukuTheme(Brightness.dark, seedColor: accentColor?.value),
    themeMode: mode,
    builder: (context, child) => WaveSyncScope(
      notifier: waveSync,
      child: InputFocusPolicy(child: child!),
    ),
    home: _ApplicationShell(
      window: window,
      nativeRegions: nativeRegions,
      library: library,
      selectFolder: selectFolder,
      session: session,
      listening: listening,
      tempo: tempo,
      theme: theme,
    ),
  );
}

class _ApplicationShell extends StatelessWidget {
  const _ApplicationShell({
    required this.window,
    required this.nativeRegions,
    this.library,
    this.selectFolder,
    this.session,
    this.listening,
    this.tempo,
    this.theme,
  });
  final WindowController window;
  final bool nativeRegions;
  final LibraryController? library;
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
          child: library != null && selectFolder != null
              ? _CloseFeedback(window: window, child: _libraryContent())
              : _foundationContent(context),
        ),
      ),
    );
  }

  Widget _libraryContent() {
    Widget page(
      Widget? footer,
      Widget? supportingPanel,
      VoidCallback? onCloseSupportingPanel,
    ) => AppBrowser(
      library: library!,
      theme: theme,
      selectFolder: selectFolder!,
      footer: footer,
      supportingPanel: supportingPanel,
      onCloseSupportingPanel: onCloseSupportingPanel,
      nativeRegions: nativeRegions,
      playTrack: session == null
          ? null
          : (track) => session!.playCollection(
              () => _readPlaybackTracks(library!),
              selected: _playbackTrack(track),
            ),
      playNext: session == null
          ? null
          : (track) => session!.playNext(_playbackTrack(track)),
      addToQueue: session == null
          ? null
          : (track) => session!.append(_playbackTrack(track)),
    );
    return session == null
        ? page(null, null, null)
        : PlaybackWorkspace(
            session: session!,
            listening: listening,
            tempo: tempo,
            browserBuilder: page,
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
                  key: const ValueKey('about'),
                  onPressed: () => showAboutDialog(
                    context: context,
                    applicationName: strings.appName,
                    applicationVersion: '0.1.0',
                    children: [Text(strings.appDescription)],
                  ),
                  child: Text(strings.aboutApp),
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

PlaybackTrack _playbackTrack(TrackSummary track) => PlaybackTrack(
  id: track.id,
  path: track.path,
  title: track.title,
  artist: track.artist,
  album: track.album,
  artworkPath: track.artworkPath,
  measuredDuration: track.durationMeasured && track.durationMs != null
      ? Duration(milliseconds: track.durationMs!)
      : null,
);

Future<List<PlaybackTrack>> _readPlaybackTracks(
  LibraryController library,
) async {
  if (library.isRetiring || library.failure == 'storage') {
    throw QueueFailure.load;
  }
  final tracks = library.snapshot.tracks.where((t) => !t.unplayable);
  if (tracks.length > QueueSnapshot.maxEntries) throw QueueFailure.limit;
  return tracks.map(_playbackTrack).toList(growable: false);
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
      ongoing: true,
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
