import 'dart:async';
import 'dart:io';

import 'package:bass_bpm/bass_bpm.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:file_selector/file_selector.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

import '../../features/library/application/library_controller.dart';
import '../../features/library/adapters/sqlite_library_gateway.dart';
import '../../features/library/adapters/native_library_sort_store.dart';
import '../../features/playback/adapters/mpv_playback_backend.dart';
import '../../features/playback/application/playback_controller.dart';
import '../../features/playback/domain/playback_state.dart';
import '../../features/playback/application/listening_controller.dart';
import '../../features/playback/application/playback_tempo.dart';
import '../../features/playback/adapters/mpv_tempo_analyzer.dart';
import '../../features/playback/adapters/local_listening_details_reader.dart';
import '../../features/playback/adapters/native_lyric_offset_store.dart';
import '../../features/playback/adapters/native_volume_preference_store.dart';
import '../../features/playback/application/playback_session.dart';
import '../../features/playback/application/wave_sync_controller.dart';
import '../../features/playback/adapters/mpv_calibration_audio.dart';
import '../../features/playback/adapters/native_wave_delay_store.dart';
import '../../features/playback/adapters/windows_wave_output.dart';

import '../../features/settings/adapters/native_theme_preference_store.dart';
import '../../features/settings/application/theme_controller.dart';

import '../appearance/native_accent_color_source.dart';
import '../library_playback.dart';
import '../presentation/shizuku_app.dart';
import '../activation/activation_controller.dart';
import '../activation/native_activation_source.dart';
import '../window/native_window_backend.dart';
import '../window/window_controller.dart';

void bootstrap() {
  WidgetsFlutterBinding.ensureInitialized();
  MpvPlaybackBackend.registerLicenses();
  LicenseRegistry.addLicense(
    () => Stream.fromIterable([
      LicenseEntryWithLineBreaks(['BASS'], bassLicense),
      LicenseEntryWithLineBreaks(['BASS FX'], bassFxLicense),
    ]),
  );
  // Native chrome and size changes synchronously dispatch window metrics.
  // Configure the window before the widget tree starts building.
  final backend = NativeWindowBackend.create();
  runApp(_ApplicationHost(backend: backend));
}

class _ApplicationHost extends StatefulWidget {
  const _ApplicationHost({required this.backend});

  final NativeWindowBackend backend;

  @override
  State<_ApplicationHost> createState() => _ApplicationHostState();
}

class _ApplicationHostState extends State<_ApplicationHost> {
  late final ThemeController _theme;
  late final NativeAccentColorSource _accentColor;
  late final WindowController _window;
  late final LibraryController _library;
  late final PlaybackController _playback;
  late final PlaybackSession _session;
  late final ListeningController _listening;
  late final PlaybackTempo _tempo;
  late final WaveSyncController _waveSync;
  late final ActivationController _activation;
  late final NativeActivationSource _activationSource;

  PlaybackTrack? _lastFailure;

  void _checkFailedTrack() {
    final state = _playback.snapshot;
    if (state.failure != PlaybackFailure.invalidMedia) {
      _lastFailure = null;
      return;
    }
    final track = state.track;
    if (track == null || track.id == null || identical(track, _lastFailure)) {
      return;
    }
    _lastFailure = track;
    if (_library.snapshot.tracks.any(
      (t) => t.id == track.id && t.path == track.path && t.playable,
    )) {
      unawaited(_library.retryTrack(track.id!));
    }
  }

  @override
  void initState() {
    super.initState();
    _theme = ThemeController(const NativeThemePreferenceStore());
    _accentColor = NativeAccentColorSource();
    unawaited(_accentColor.initialize());
    final backend = widget.backend;
    _library = LibraryController(() async {
      final acceptanceDirectory =
          Platform.environment['SHIZUKU_DATA_DIRECTORY'];
      if (acceptanceDirectory != null && acceptanceDirectory.isNotEmpty) {
        return SqliteLibraryGateway.open(p.absolute(acceptanceDirectory));
      }
      final directory = await getApplicationSupportDirectory();
      return SqliteLibraryGateway.open(p.join(directory.path, 'Shizuku'));
    });
    _playback = PlaybackController(
      MpvPlaybackBackend.create,
      volumeStore: const NativeVolumePreferenceStore(),
    );
    _playback.addListener(_checkFailedTrack);
    _session = PlaybackSession(
      _playback,
      resolveTrack: (track) => resolveLibraryTrack(_library, track),
    );
    _tempo = PlaybackTempo(_playback, MpvTempoAnalyzer());
    _waveSync = WaveSyncController(
      _playback,
      const NativeWaveDelayStore(),
      MpvCalibrationAudio.new,
      const WindowsWaveOutput(),
    );
    _listening = ListeningController(
      _playback,
      const LocalListeningDetailsReader(),
      const NativeLyricOffsetStore(),
    );
    _activation = ActivationController(
      session: _session,
      activateWindow: () => backend.show(restoreMinimized: true),
    );
    _activationSource = NativeActivationSource();
    _window = WindowController(
      backend,
      beforeClose: () async {
        await _activationSource.beginClose();
        await _waveSync.retire();
        await _tempo.retire();
        await _listening.retire();
        await _session.retire();
        await _library.retire();
      },
    );
    _library.initialize();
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

  @override
  Widget build(BuildContext context) => ShizukuApp(
    window: _window,
    theme: _theme,
    sortStore: const NativeLibrarySortStore(),
    accentColor: _accentColor,
    library: _library,
    session: _session,
    listening: _listening,
    tempo: _tempo,
    waveSync: _waveSync,
    selectFolder: () => getDirectoryPath(),
  );

  @override
  void dispose() {
    _activationSource.dispose();
    _activation.dispose();
    _window.dispose();
    _waveSync.dispose();
    _tempo.dispose();
    _listening.dispose();
    _session.dispose();
    _playback.removeListener(_checkFailedTrack);
    _playback.dispose();
    _library.dispose();
    _theme.dispose();
    _accentColor.dispose();
    super.dispose();
  }
}
