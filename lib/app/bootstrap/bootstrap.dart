import 'dart:async';
import 'dart:io';

import 'package:bass_bpm/bass_bpm.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:file_selector/file_selector.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

import '../../features/library/application/library_controller.dart';
import '../../features/library/adapters/local_song_file_reader.dart';
import '../../features/library/adapters/local_personal_files.dart';
import '../../features/library/adapters/sqlite_library_gateway.dart';
import '../../features/library/adapters/native_library_sort_store.dart';
import '../../features/playback/adapters/mpv_playback_backend.dart';
import '../../features/playback/application/playback_controller.dart';
import '../../features/playback/application/listening_controller.dart';
import '../../features/playback/application/listening_history.dart';
import '../../features/playback/application/playback_tempo.dart';
import '../../features/playback/adapters/mpv_tempo_analyzer.dart';
import '../../features/playback/adapters/local_listening_details_reader.dart';
import '../../features/playback/adapters/native_lyric_offset_store.dart';
import '../../features/playback/adapters/native_volume_preference_store.dart';
import '../../features/playback/adapters/native_audio_preference_store.dart';
import '../../features/playback/application/playback_session.dart';
import '../../features/playback/application/playback_recovery.dart';
import '../../features/playback/application/wave_sync_controller.dart';
import '../../features/playback/adapters/mpv_calibration_audio.dart';
import '../../features/playback/adapters/native_wave_delay_store.dart';
import '../../features/playback/adapters/windows_wave_output.dart';

import '../../features/settings/adapters/native_theme_preference_store.dart';
import '../../features/settings/adapters/native_appearance_preference_store.dart';
import '../../features/settings/application/appearance_controller.dart';
import '../../features/settings/presentation/appearance_scope.dart';
import '../../features/playback/application/system_media_binding.dart';
import '../../features/playback/adapters/windows_system_media.dart';
import '../../l10n/app_localizations.dart';
import '../../features/settings/application/theme_controller.dart';

import '../../features/tags/adapters/local_tag_editor.dart';

import '../appearance/native_accent_color_source.dart';
import '../desktop/desktop_settings.dart';
import '../desktop/native_desktop_settings.dart';
import '../desktop/windows_tray.dart';
import '../presentation/close_prompt.dart';
import '../presentation/desktop_settings_section.dart';
import '../window/player_window.dart';
import '../library_playback.dart';
import '../presentation/shizuku_app.dart';
import '../activation/activation_controller.dart';
import '../activation/native_activation_source.dart';
import '../window/file_explorer.dart';
import '../window/native_window_backend.dart';
import '../window/window_controller.dart';
import '../window/native_window_placement_store.dart';

void bootstrap() {
  WidgetsFlutterBinding.ensureInitialized();
  MpvPlaybackBackend.registerLicenses();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'ShizukuSeek (Material Symbols Rounded)',
    ], await rootBundle.loadString('assets/icons/LICENSE.txt'));
  });
  LicenseRegistry.addLicense(
    () => Stream.fromIterable([
      LicenseEntryWithLineBreaks(['BASS'], bassLicense),
      LicenseEntryWithLineBreaks(['BASS FX'], bassFxLicense),
    ]),
  );
  // Native chrome and size changes synchronously dispatch window metrics.
  // Configure the window before the widget tree starts building.
  final isolated =
      Platform.environment['SHIZUKU_DATA_DIRECTORY']?.isNotEmpty ?? false;
  final backend = NativeWindowBackend.create(
    store: isolated ? null : const NativeWindowPlacementStore(),
  );
  runApp(_ApplicationHost(backend: backend, isolated: isolated));
}

class _ApplicationHost extends StatefulWidget {
  const _ApplicationHost({required this.backend, required this.isolated});

  final NativeWindowBackend backend;
  final bool isolated;

  @override
  State<_ApplicationHost> createState() => _ApplicationHostState();
}

class _ApplicationHostState extends State<_ApplicationHost> {
  late final ThemeController _theme;
  late final NativeAccentColorSource _accentColor;
  late final WindowController _window;
  final _prompt = ClosePrompt();
  late final PlayerWindow _forms;
  late final WindowsTray _tray;
  late final DesktopSettings _desktop;
  late final AppearanceController _appearance;
  late final SystemMediaBinding _systemMedia;
  late final LibraryController _library;
  late final PlaybackController _playback;
  late final PlaybackSession _session;
  late final PlaybackRecovery _recovery;
  final _history = ListeningHistory();
  late final ListeningController _listening;
  late final PlaybackTempo _tempo;
  late final WaveSyncController _waveSync;
  late final ActivationController _activation;
  late final NativeActivationSource _activationSource;

  late final LibraryPlaybackBinding _libraryPlayback;

  @override
  void initState() {
    super.initState();
    _theme = ThemeController(const NativeThemePreferenceStore());
    _accentColor = NativeAccentColorSource();
    unawaited(_accentColor.initialize());
    final backend = widget.backend;
    _forms = PlayerWindow(backend);
    _appearance = AppearanceController(const NativeAppearancePreferenceStore());
    _library = LibraryController(() async {
      final acceptanceDirectory =
          Platform.environment['SHIZUKU_DATA_DIRECTORY'];
      final directory =
          acceptanceDirectory != null && acceptanceDirectory.isNotEmpty
          ? p.absolute(acceptanceDirectory)
          : p.join((await getApplicationSupportDirectory()).path, 'Shizuku');
      final gateway = await SqliteLibraryGateway.open(
        directory,
        editor: const LocalTagEditor(),
      );
      _history.connect(gateway);
      await _recovery.connect(gateway);
      return gateway;
    }, files: const LocalPersonalFiles());
    _playback = PlaybackController(
      MpvPlaybackBackend.create,
      volumeStore: const NativeVolumePreferenceStore(),
      audioStore: widget.isolated ? null : const NativeAudioPreferenceStore(),
      devices: const WindowsWaveOutput(),
    );
    _session = PlaybackSession(
      _playback,
      resolveTrack: (track) => resolveLibraryTrack(_library, track),
      catalogChanges: _library,
      onListened: _history.record,
    );
    _recovery = PlaybackRecovery(_session);
    _tempo = PlaybackTempo(_playback, MpvTempoAnalyzer());
    _waveSync = WaveSyncController(
      _playback,
      const NativeWaveDelayStore(),
      () => MpvCalibrationAudio(outputId: _playback.audio.output!.selectedId),
      _playback.audio.output!,
    );
    _listening = ListeningController(
      _playback,
      const LocalListeningDetailsReader(),
      const NativeLyricOffsetStore(),
    );
    _libraryPlayback = LibraryPlaybackBinding(_library, _playback, _listening);
    _systemMedia = SystemMediaBinding(
      _session,
      _listening,
      WindowsSystemMedia(),
    );
    _desktop = DesktopSettings(
      widget.isolated ? null : const NativeDesktopStore(),
      NativeShortcuts(),
      _command,
    );
    _activation = ActivationController(
      session: _session,
      beforeExternal: _recovery.capture,
      activateWindow: () => backend.show(restoreMinimized: true),
    );
    _activationSource = NativeActivationSource();
    _window = WindowController(
      backend,
      shouldExit: () => _prompt.shouldExit(
        _desktop,
        trayAvailable: _tray.available,
        hide: backend.hide,
      ),
      beforeClose: () async {
        await _activationSource.beginClose();
        await _systemMedia.retire();
        await _waveSync.retire();
        await _tempo.retire();
        await _listening.retire();
        await _recovery.close();
        await _history.close();
        await _session.retire();
        await _library.retire();
        _desktop.retire();
        _tray.dispose();
      },
    );
    _tray = WindowsTray(
      _session,
      _listening,
      lookupAppLocalizations(const Locale('zh')),
      show: () => backend.show(restoreMinimized: true),
      exit: () {
        if (!_prompt.exitFromTray()) unawaited(_window.exit());
      },
    );
    _window.addListener(_showCloseFailure);
    unawaited(_library.initialize());
    unawaited(
      _activationSource.start(_activation.open).catchError((
        Object error,
        StackTrace stack,
      ) {
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stack,
            library: 'activation',
          ),
        );
      }),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) backend.show();
    });
  }

  void _showCloseFailure() {
    if (_window.closeFailed) widget.backend.show(restoreMinimized: true);
  }

  void _command(DesktopCommand command) {
    if (!mounted || _window.isClosing) return;
    switch (command) {
      case DesktopCommand.togglePlay:
        unawaited(_session.toggleOrRetry());
      case DesktopCommand.previous:
        if (_session.canPrevious) unawaited(_session.previous());
      case DesktopCommand.next:
        if (_session.canNext) unawaited(_session.next());
      case DesktopCommand.volumeUp:
      case DesktopCommand.volumeDown:
        unawaited(
          _playback.setVolume(
            _playback.snapshot.volume +
                (command == DesktopCommand.volumeUp ? 0.05 : -0.05),
          ),
        );
      case DesktopCommand.toggleWindow:
        final backend = widget.backend;
        if (!backend.foreground.value) {
          backend.show(restoreMinimized: true);
        } else if (_tray.available) {
          backend.hide();
        } else {
          backend.minimize();
        }
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: widget.backend.foreground,
    builder: (_, visible, child) => TickerMode(enabled: visible, child: child!),
    child: PlayerWindowScope(
      notifier: _forms,
      child: AppearanceScope(
        notifier: _appearance,
        child: DesktopSettingsScope(
          notifier: _desktop,
          child: ShizukuApp(
            navigatorKey: _prompt.navigator,
            window: _window,
            readSongFile: readLocalSongFile,
            explorer: openInExplorer,
            theme: _theme,
            sortStore: const NativeLibrarySortStore(),
            accentColor: _accentColor,
            library: _library,
            session: _session,
            listening: _listening,
            tempo: _tempo,
            waveSync: _waveSync,
            selectFolder: () => getDirectoryPath(),
          ),
        ),
      ),
    ),
  );

  @override
  void dispose() {
    _activationSource.dispose();
    _activation.dispose();
    _tray.dispose();
    _desktop.dispose();
    _appearance.dispose();
    _forms.dispose();
    unawaited(_systemMedia.retire());
    _window.removeListener(_showCloseFailure);
    _window.dispose();
    _waveSync.dispose();
    _tempo.dispose();
    _libraryPlayback.dispose();
    _listening.dispose();
    unawaited(_recovery.close());
    unawaited(_history.close());
    _session.dispose();
    _playback.dispose();
    _library.dispose();
    _theme.dispose();
    _accentColor.dispose();
    super.dispose();
  }
}
