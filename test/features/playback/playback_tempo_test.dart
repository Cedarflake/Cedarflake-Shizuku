import 'dart:async';

import 'package:cedarflake_shizuku/features/playback/application/playback_controller.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_tempo.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_state.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_playback_backend.dart';

void main() {
  test('joins superseded analysis before starting the latest track', () async {
    final playback = PlaybackController(() async => FakePlaybackBackend());
    final analyzer = _Analyzer();
    final tempo = PlaybackTempo(playback, analyzer);
    Future<void> select(String path) =>
        playback.playTrack(PlaybackTrack(path: path, title: path));

    await select('a.flac');
    final first = analyzer.jobs.single;
    await select('b.flac');
    await select('c.flac');
    expect(first.cancelled, isTrue);
    expect(analyzer.paths, ['a.flac']);
    first.completion.complete(90);
    await Future<void>.delayed(Duration.zero);
    expect(analyzer.paths, ['a.flac', 'c.flac']);
    expect(tempo.bpm, isNull);
    analyzer.jobs.last.completion.complete(120);
    await Future<void>.delayed(Duration.zero);
    expect(tempo.bpm, 120);
    await playback.togglePlaying();
    expect(analyzer.paths, ['a.flac', 'c.flac']);
    expect(tempo.bpm, 120);

    await select('d.flac');
    expect(tempo.bpm, isNull);
    var retired = false;
    final retirement = tempo.retire().then((_) => retired = true);
    await Future<void>.delayed(Duration.zero);
    expect(retired, isFalse);
    expect(analyzer.jobs.last.cancelled, isTrue);
    analyzer.jobs.last.completion.complete(180);
    await retirement;
    expect(tempo.bpm, isNull);
    tempo.dispose();
    await playback.retire();
    playback.dispose();
  });

  test(
    'unavailable analysis leaves playback usable and later tracks recover',
    () async {
      final playback = PlaybackController(() async => FakePlaybackBackend());
      final analyzer = _Analyzer();
      final tempo = PlaybackTempo(playback, analyzer);
      await playback.playTrack(const PlaybackTrack(path: 'a.wav', title: 'A'));
      analyzer.jobs.single.completion.completeError(
        StateError('decoder unavailable'),
      );
      await Future<void>.delayed(Duration.zero);
      expect(tempo.bpm, isNull);
      expect(playback.snapshot.phase, PlaybackPhase.playing);
      await playback.playTrack(const PlaybackTrack(path: 'b.wav', title: 'B'));
      analyzer.jobs.last.completion.complete(100);
      await Future<void>.delayed(Duration.zero);
      expect(tempo.bpm, 100);
      await tempo.retire();
      tempo.dispose();
      await playback.retire();
      playback.dispose();
    },
  );
}

class _Analyzer implements TempoAnalyzer {
  final paths = <String>[];
  final jobs = <_Analysis>[];

  @override
  TempoAnalysis analyze(String path) {
    paths.add(path);
    final job = _Analysis();
    jobs.add(job);
    return job;
  }
}

class _Analysis implements TempoAnalysis {
  final completion = Completer<double?>();
  bool cancelled = false;
  @override
  Future<double?> get result => completion.future;
  @override
  void cancel() {
    cancelled = true;
  }
}
