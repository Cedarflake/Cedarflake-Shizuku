import 'package:cedarflake_shizuku/app/bootstrap/library_session.dart';
import 'package:cedarflake_shizuku/app/library_playback.dart';
import 'package:cedarflake_shizuku/features/library/domain/personal_library.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_backend.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_controller.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../../support/fake_playback_backend.dart';
import '../../support/metadata_fixture.dart';

void main() {
  test('closing the shared catalog flushes history and restores the queue without opening a decoder', () async {
    final files = MetadataFixture();
    final source = files.copy('tagged.flac');
    final catalog = p.join(files.directory.path, 'catalog');
    final backends = <FakePlaybackBackend>[];
    LibrarySession create() => LibrarySession(
      dataDirectory: catalog,
      playback: PlaybackController(() async {
        final backend = FakePlaybackBackend();
        backends.add(backend);
        return backend;
      }),
    );

    final first = create();
    try {
      await first.library.initialize();
      await first.library.collections.changeCollection(
        FavoriteFile(source.path),
      );
      await first.library.refresh();
      final song = libraryPlaybackTrack(first.library.snapshot.tracks.single);
      await first.session.playTrack(song);
      backends.single.events.add(
        const PlaybackUpdate(duration: Duration(seconds: 3), completed: true),
      );
      await first.session.playTrack(song);
      first.session.append(song);
      await first.session.togglePlaying();
      await first.playback.seek(const Duration(seconds: 1));
    } finally {
      await first.retire();
      first.dispose();
    }
    expect(backends.every((backend) => backend.closed), isTrue);
    backends.clear();

    final reopened = create();
    try {
      await reopened.library.initialize();
      final snapshot = reopened.library.snapshot;
      final id = snapshot.tracks.single.id;
      expect(snapshot.history[id]?.plays, 1);
      expect(reopened.session.snapshot.entries.map((entry) => entry.track.id), [
        id,
        id,
      ]);
      expect(reopened.playback.snapshot.phase, PlaybackPhase.paused);
      expect(reopened.playback.snapshot.position, const Duration(seconds: 1));
      expect(backends, isEmpty);
    } finally {
      await reopened.retire();
      reopened.dispose();
    }
  });
}
