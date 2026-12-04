import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:file_selector/file_selector.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

import '../../features/library/application/library_controller.dart';
import '../../features/library/adapters/sqlite_library_gateway.dart';
import '../../features/playback/adapters/mpv_playback_backend.dart';
import '../../features/playback/application/playback_controller.dart';
import '../../features/playback/application/playback_session.dart';

import '../presentation/shizuku_app.dart';
import '../activation/activation_controller.dart';
import '../activation/native_activation_source.dart';
import '../window/native_window_backend.dart';
import '../window/window_controller.dart';

void bootstrap() {
  WidgetsFlutterBinding.ensureInitialized();
  MpvPlaybackBackend.registerLicenses();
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
  late final WindowController _window;
  late final LibraryController _library;
  late final PlaybackController _playback;
  late final PlaybackSession _session;
  late final ActivationController _activation;
  late final NativeActivationSource _activationSource;

  @override
  void initState() {
    super.initState();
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
    _playback = PlaybackController(MpvPlaybackBackend.create);
    _session = PlaybackSession(_playback);
    _activation = ActivationController(
      session: _session,
      activateWindow: () => backend.show(restoreMinimized: true),
    );
    _activationSource = NativeActivationSource();
    _window = WindowController(
      backend,
      beforeClose: () async {
        await _activationSource.beginClose();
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
    library: _library,
    session: _session,
    selectFolder: () => getDirectoryPath(),
  );

  @override
  void dispose() {
    _activationSource.dispose();
    _activation.dispose();
    _window.dispose();
    _session.dispose();
    _playback.dispose();
    _library.dispose();
    super.dispose();
  }
}
