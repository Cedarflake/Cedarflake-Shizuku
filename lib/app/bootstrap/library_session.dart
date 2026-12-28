import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../features/library/adapters/files/local_personal_files.dart';
import '../../features/library/adapters/catalog/sqlite_library_gateway.dart';
import '../../features/library/application/library_controller.dart';
import '../../features/playback/application/listening/listening_history.dart';
import '../../features/playback/application/playback_controller.dart';
import '../../features/playback/application/listening/playback_recovery.dart';
import '../../features/playback/application/playback_session.dart';
import '../../features/tags/adapters/local_tag_editor.dart';
import '../library_playback.dart';
import '../window/file_explorer.dart';

/// Owns the player and the catalog that stores its queue and listening history.
class LibrarySession {
  LibrarySession({required this.playback, required String? dataDirectory}) {
    final rebindings = PlaybackRebindings(() sync* {
      yield* recovery.referencedTokens;
      yield* _history.pendingTokens;
    });
    library = LibraryController(() async {
      if (Platform.isMacOS &&
          (dataDirectory == null || dataDirectory.isEmpty)) {
        await restoreMusicFolders();
      }
      final directory = dataDirectory != null && dataDirectory.isNotEmpty
          ? p.absolute(dataDirectory)
          : p.join((await getApplicationSupportDirectory()).path, 'Shizuku');
      final gateway = await SqliteLibraryGateway.open(
        directory,
        editor: const LocalTagEditor(),
        rebindings: rebindings,
      );
      _history.connect(gateway);
      await recovery.connect(gateway);
      return gateway;
    }, files: const LocalPersonalFiles());
    session = PlaybackSession(
      playback,
      resolveTrack: (track) => resolveLibraryTrack(library, track),
      catalogChanges: library,
      onListened: _history.record,
    );
    recovery = PlaybackRecovery(session);
  }

  final PlaybackController playback;
  late final LibraryController library;
  late final PlaybackSession session;
  late final PlaybackRecovery recovery;
  final _history = ListeningHistory();

  Future<void> retire() async {
    // Capture the last accepted edit and stop accepting commands in one turn.
    // Both writers still need the catalog until their final writes finish.
    await Future.wait<void>([
      recovery.close(),
      _history.close(),
      session.retire(),
    ]);
    await library.retire();
  }

  void dispose() {
    unawaited(recovery.close());
    unawaited(_history.close());
    session.dispose();
    playback.dispose();
    library.dispose();
  }
}
