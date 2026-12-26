import 'dart:async';

import 'package:cedarflake_shizuku/app/library_playback.dart';
import 'package:cedarflake_shizuku/audio/song_identity.dart';
import 'package:cedarflake_shizuku/features/library/domain/library_snapshot.dart';
import 'package:cedarflake_shizuku/features/playback/application/listening/listening_controller.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_controller.dart';
import 'package:cedarflake_shizuku/features/playback/domain/listening_details.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_state.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_playback_backend.dart';

void main() {
  test(
    'coalesces replacement reads and retires without publishing old details',
    () async {
      final playback = PlaybackController(() async => FakePlaybackBackend());
      final reader = _Reader();
      final listening = ListeningController(playback, reader, _Offsets());
      await playback.playTrack(const PlaybackTrack(path: 'a.flac', title: 'A'));
      await playback.playTrack(const PlaybackTrack(path: 'b.flac', title: 'B'));
      await playback.playTrack(const PlaybackTrack(path: 'c.flac', title: 'C'));
      expect(reader.paths, ['a.flac']);
      reader.requests
          .removeAt(0)
          .complete(const ListeningDetails(title: 'Old'));
      await Future<void>.delayed(Duration.zero);
      expect(reader.paths, ['a.flac', 'c.flac']);
      expect(listening.details.title, isNull);
      final retired = listening.retire();
      reader.requests
          .removeAt(0)
          .complete(const ListeningDetails(title: 'Late'));
      await retired;
      expect(listening.details.title, isNull);
      listening.dispose();
      await playback.retire();
      playback.dispose();
    },
  );

  test('library overrides are isolated from a reused path and a saved zero wins over legacy data', () async {
    final playback = PlaybackController(() async => FakePlaybackBackend());
    final offsets = _Offsets();
    final listening = ListeningController(
      playback,
      _Reader()..immediate = true,
      offsets,
    );
    addTearDown(() async {
      await listening.retire();
      listening.dispose();
      await playback.retire();
      playback.dispose();
    });
    const path = r'C:\Music\first.flac';
    const first = TrackSummary(
      id: 1,
      sourceId: 1,
      path: r'C:\Music\moved.flac',
      title: 'First',
      identity: SongIdentity('a', legacyKey: r'c:\music\first.flac'),
    );
    const next = TrackSummary(
      id: 2,
      sourceId: 1,
      path: path,
      title: 'Second',
      identity: SongIdentity('b'),
    );
    offsets.values[path.toLowerCase()] = const Duration(milliseconds: 300);

    Future<int> read(TrackSummary track) async {
      await playback.playTrack(libraryPlaybackTrack(track));
      return listening.offset.inMilliseconds;
    }

    expect(await read(next), 0);
    listening.setOffset(const Duration(milliseconds: 700));
    expect(await read(first), 300);
    listening.setOffset(Duration.zero);
    expect(await read(next), 700);
    expect(await read(first), 0);
  });

  test(
    'a delayed catalog match keeps current edits and ignores a replaced file',
    () async {
      final playback = PlaybackController(() async => FakePlaybackBackend());
      final offsets = _Offsets()
        ..values['song'] = const Duration(milliseconds: 700);
      final listening = ListeningController(
        playback,
        _Reader()..immediate = true,
        offsets,
      );
      addTearDown(() async {
        await listening.retire();
        listening.dispose();
        await playback.retire();
        playback.dispose();
      });
      const first = PlaybackTrack(path: 'first.flac', title: 'A');
      const second = PlaybackTrack(path: 'second.flac', title: 'B');
      await playback.playTrack(first);
      await playback.playTrack(second);
      listening.bindIdentity(first, const SongIdentity('song'));
      expect(listening.offset, Duration.zero);
      listening.setOffset(const Duration(milliseconds: -220));
      listening.bindIdentity(second, const SongIdentity('song'));
      expect(listening.offset.inMilliseconds, -220);
      expect(offsets.values['song']?.inMilliseconds, -220);
    },
  );

  test(
    'failed offset saves remain active and can be retried per track',
    () async {
      final playback = PlaybackController(() async => FakePlaybackBackend());
      final offsets = _Offsets();
      final reader = _Reader()..immediate = true;
      final listening = ListeningController(playback, reader, offsets);
      await playback.playTrack(const PlaybackTrack(path: 'a.flac', title: 'A'));
      offsets.canSave = false;
      listening.setOffset(const Duration(milliseconds: 300));
      expect(listening.offset.inMilliseconds, 300);
      expect(listening.offsetSaveFailed, isTrue);
      offsets.canSave = true;
      listening.retry();
      expect(listening.offsetSaveFailed, isFalse);
      await playback.playTrack(const PlaybackTrack(path: 'b.flac', title: 'B'));
      expect(listening.offset, Duration.zero);
      await playback.playTrack(const PlaybackTrack(path: 'a.flac', title: 'A'));
      expect(listening.offset.inMilliseconds, 300);
      await listening.retire();
      listening.dispose();
      await playback.retire();
      playback.dispose();
    },
  );
}

class _Reader implements ListeningDetailsReader {
  final paths = <String>[];
  final requests = <Completer<ListeningDetails>>[];
  bool immediate = false;
  @override
  Future<ListeningDetails> read(PlaybackTrack track) {
    paths.add(track.path);
    if (immediate) return Future.value(const ListeningDetails());
    final request = Completer<ListeningDetails>();
    requests.add(request);
    return request.future;
  }
}

class _Offsets implements LyricOffsetStore {
  final values = <String, Duration>{};
  bool canSave = true;
  @override
  Duration? read(String key) => values[key];
  @override
  bool save(String key, Duration value) {
    if (!canSave) return false;
    values[key] = value;
    return true;
  }
}
