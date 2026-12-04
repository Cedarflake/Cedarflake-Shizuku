import 'dart:async';

import 'package:cedarflake_shizuku/features/playback/application/listening_controller.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_controller.dart';
import 'package:cedarflake_shizuku/features/playback/domain/listening_details.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_state.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_playback_backend.dart';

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
  Duration read(String path) => values[path] ?? Duration.zero;
  @override
  bool save(String path, Duration value) {
    if (!canSave) return false;
    values[path] = value;
    return true;
  }
}
