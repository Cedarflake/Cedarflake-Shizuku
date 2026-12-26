import 'dart:async';
import 'dart:io';

import 'package:bass_bpm/bass_bpm.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:file_selector/file_selector.dart';

import '../../features/library/adapters/files/local_song_file_reader.dart';
import '../../features/library/adapters/native_library_sort_store.dart';
import '../../features/library/application/browsing/library_browser.dart';
import '../../features/playback/adapters/mpv/mpv_playback_backend.dart';
import '../../features/playback/application/playback_controller.dart';
import '../../features/playback/application/listening/listening_controller.dart';
import '../../features/playback/application/timing/playback_tempo.dart';
import '../../features/playback/adapters/analysis/mpv_tempo_analyzer.dart';
import '../../features/playback/adapters/files/local_listening_details_reader.dart';
import '../../features/playback/adapters/preferences/native_lyric_offset_store.dart';
import '../../features/playback/adapters/preferences/native_volume_preference_store.dart';
import '../../features/playback/adapters/preferences/native_audio_preference_store.dart';
import '../../features/playback/application/timing/wave_sync_controller.dart';
import '../../features/playback/adapters/mpv/mpv_calibration_audio.dart';
import '../../features/playback/adapters/preferences/native_wave_delay_store.dart';
import '../../features/playback/adapters/desktop/desktop_output_devices.dart';

import '../../features/settings/adapters/native_theme_preference_store.dart';
import '../../features/settings/adapters/native_appearance_preference_store.dart';
import '../../features/settings/application/appearance_controller.dart';
import '../../features/settings/presentation/appearance_scope.dart';
import '../../features/playback/application/system_media_binding.dart';
import '../../features/playback/adapters/desktop/desktop_system_media.dart';
import '../../features/settings/application/theme_controller.dart';

import '../appearance/native_accent_color_source.dart';
import '../desktop/desktop_settings.dart';
import '../desktop/native_desktop_settings.dart';
import '../desktop/desktop_tray.dart';
import '../desktop/desktop_taskbar.dart';
import '../presentation/close_prompt.dart';
import '../presentation/interface_locale.dart';
import '../presentation/desktop_settings_section.dart';
import '../window/player_window.dart';
import '../library_playback.dart';
import '../presentation/shizuku_app.dart';
import '../presentation/shizuku_licenses.dart' show shizukuVersion;
import '../../features/settings/presentation/update_settings.dart';
import '../../features/updates/application/app_updates.dart';
import '../../features/updates/adapters/windows_updates.dart';
import '../activation/activation_controller.dart';
import '../activation/native_activation_source.dart';
import '../window/file_explorer.dart';
import '../window/native_window_backend.dart';
import '../window/window_controller.dart';
import '../window/native_window_placement_store.dart';
import 'library_session.dart';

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
  final dataDirectory = Platform.environment['SHIZUKU_DATA_DIRECTORY'];
  final isolated = dataDirectory?.isNotEmpty ?? false;
  final backend = NativeWindowBackend.create(
    store: isolated ? null : const NativeWindowPlacementStore(),
  );
  runApp(_ApplicationHost(backend: backend, dataDirectory: dataDirectory));
}

class _ApplicationHost extends StatefulWidget {
  const _ApplicationHost({required this.backend, required this.dataDirectory});

  final NativeWindowBackend backend;
  final String? dataDirectory;
  bool get isolated => dataDirectory?.isNotEmpty ?? false;

  @override
  State<_ApplicationHost> createState() => _ApplicationHostState();
}

class _ApplicationHostState extends State<_ApplicationHost> {
  late final ThemeController _theme;
  late final NativeAccentColorSource _accentColor;
  late final WindowController _window;
  late final AppUpdates _updates;
  final _prompt = ClosePrompt();
  late final PlayerWindow _forms;
  late final DesktopTray _tray;
  DesktopTaskbar? _taskbar;
  late final DesktopSettings _desktop;
  late final AppearanceController _appearance;
  late final InterfaceLocale _locale;
  late final SystemMediaBinding _systemMedia;
  late final LibrarySession _music;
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
    _locale = InterfaceLocale(_appearance);
    _music = LibrarySession(
      dataDirectory: widget.dataDirectory,
      playback: PlaybackController(
        MpvPlaybackBackend.create,
        volumeStore: const NativeVolumePreferenceStore(),
        audioStore: widget.isolated ? null : const NativeAudioPreferenceStore(),
        devices: desktopOutputDevices(),
      ),
    );
    _tempo = PlaybackTempo(_music.playback, MpvTempoAnalyzer());
    _waveSync = WaveSyncController(
      _music.playback,
      const NativeWaveDelayStore(),
      () => MpvCalibrationAudio(
        outputId: _music.playback.audio.output!.selectedId,
      ),
      _music.playback.audio.output!,
    );
    _listening = ListeningController(
      _music.playback,
      const LocalListeningDetailsReader(),
      const NativeLyricOffsetStore(),
    );
    _libraryPlayback = LibraryPlaybackBinding(
      _music.library,
      _music.playback,
      _listening,
    );
    _systemMedia = SystemMediaBinding(
      _music.session,
      _listening,
      DesktopSystemMedia(),
    );
    _desktop = DesktopSettings(
      widget.isolated ? null : const NativeDesktopStore(),
      NativeShortcuts(),
      _command,
    );
    _activation = ActivationController(
      session: _music.session,
      beforeExternal: _music.recovery.capture,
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
        await _updates.retire();
        await _activationSource.beginClose();
        _taskbar?.dispose();
        await _systemMedia.retire();
        await _waveSync.retire();
        await _tempo.retire();
        await _listening.retire();
        if (Platform.isMacOS &&
            !widget.isolated &&
            !_music.library.loading &&
            !_music.library.blocked) {
          await retainMusicFolders(
            _music.library.snapshot.sources.map((s) => s.path).toList(),
          );
        }
        await _music.retire();
        _desktop.retire();
        _tray.dispose();
        await _updates.commitRestart();
      },
    );
    _updates = AppUpdates(
      WindowsUpdates(shizukuVersion, enabled: !widget.isolated),
      exit: _window.exit,
      canExit: () => !_window.isClosing && _music.library.canMutate,
    );
    _tray = DesktopTray(
      _music.session,
      _listening,
      _locale,
      show: () => backend.show(restoreMinimized: true),
      exit: () {
        if (!_prompt.exitFromTray()) unawaited(_window.exit());
      },
    );
    _window.addListener(_showCloseFailure);
    unawaited(_music.library.initialize());
    unawaited(
      _activationSource.start(_activation.openBatch).catchError((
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
      if (!mounted || _window.isClosing) return;
      backend.show();
      if (Platform.isWindows) {
        unawaited(_updates.initialize());
        _taskbar = DesktopTaskbar(
          backend.nativeWindow,
          _music.session,
          _listening,
          _music.library,
          _locale,
        );
      }
    });
  }

  void _showCloseFailure() {
    if (_window.closeFailed) widget.backend.show(restoreMinimized: true);
  }

  void _command(DesktopCommand command) {
    if (!mounted || _window.isClosing) return;
    switch (command) {
      case DesktopCommand.togglePlay:
        unawaited(_music.session.toggleOrRetry());
      case DesktopCommand.previous:
        if (_music.session.canPrevious) unawaited(_music.session.previous());
      case DesktopCommand.next:
        if (_music.session.canNext) unawaited(_music.session.next());
      case DesktopCommand.volumeUp:
      case DesktopCommand.volumeDown:
        unawaited(
          _music.playback.setVolume(
            _music.playback.snapshot.volume +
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
    child: UpdateScope(
      notifier: _updates,
      child: PlayerWindowScope(
        notifier: _forms,
        nativeWindow: widget.backend.nativeWindow,
        child: AppearanceScope(
          notifier: _appearance,
          child: DesktopSettingsScope(
            notifier: _desktop,
            child: ShizukuApp(
              navigatorKey: _prompt.navigator,
              locale: _locale,
              window: _window,
              readSongFile: readLocalSongFile,
              explorer: openInExplorer,
              theme: _theme,
              createBrowser: (library) =>
                  LibraryBrowser(library, const NativeLibrarySortStore()),
              accentColor: _accentColor,
              library: _music.library,
              session: _music.session,
              listening: _listening,
              tempo: _tempo,
              waveSync: _waveSync,
              selectFolder: () => widget.isolated
                  ? getDirectoryPath()
                  : selectMusicFolder(() => getDirectoryPath()),
            ),
          ),
        ),
      ),
    ),
  );

  @override
  void dispose() {
    _updates.dispose();
    _activationSource.dispose();
    _activation.dispose();
    _taskbar?.dispose();
    _tray.dispose();
    _desktop.dispose();
    _locale.dispose();
    _appearance.dispose();
    _forms.dispose();
    unawaited(_systemMedia.retire());
    _window.removeListener(_showCloseFailure);
    _window.dispose();
    _waveSync.dispose();
    _tempo.dispose();
    _libraryPlayback.dispose();
    _listening.dispose();
    _music.dispose();
    _theme.dispose();
    _accentColor.dispose();
    super.dispose();
  }
}
