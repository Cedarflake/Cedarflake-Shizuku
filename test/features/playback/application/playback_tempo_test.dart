import 'dart:async';

import 'package:cedarflake_shizuku/features/playback/application/playback_controller.dart';
import 'package:cedarflake_shizuku/features/playback/application/ports/playback_backend.dart';
import 'package:cedarflake_shizuku/features/playback/application/timing/playback_tempo.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_dynamics.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_phrasing.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_state.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_playback_backend.dart';

void main() {
  test('slow analysis coalesces normal progress without starvation', () async {
    final backend = FakePlaybackBackend();
    final playback = PlaybackController(() async => backend);
    final analyzer = _Analyzer();
    final tempo = PlaybackTempo(playback, analyzer);
    await playback.playTrack(
      const PlaybackTrack(path: 'slow.flac', title: 'Slow'),
    );
    final first = analyzer.jobs.single;
    for (final second in [6, 8, 10, 12]) {
      backend.events.add(PlaybackUpdate(position: Duration(seconds: second)));
    }
    expect(analyzer.jobs, hasLength(1));
    expect(first.cancelled, isFalse);
    first.completion.complete(90);
    await Future<void>.delayed(Duration.zero);
    expect(tempo.bpm, 90);
    expect(analyzer.jobs, hasLength(2));
    expect(analyzer.starts.last, const Duration(seconds: 6));
    final retirement = tempo.retire();
    expect(analyzer.jobs.last.cancelled, isTrue);
    analyzer.jobs.last.completion.complete(140);
    await retirement;
    expect(tempo.bpm, 90);
    tempo.dispose();
    await playback.retire();
    playback.dispose();
  });

  test('reopening the same track starts a fresh estimate history', () async {
    final backends = <FakePlaybackBackend>[];
    final playback = PlaybackController(() async {
      final backend = FakePlaybackBackend();
      backends.add(backend);
      return backend;
    });
    final analyzer = _Analyzer();
    final tempo = PlaybackTempo(playback, analyzer);
    const track = PlaybackTrack(path: 'repeat.wav', title: 'Repeat');
    await playback.playTrack(track);
    analyzer.jobs.single.completion.complete(90);
    await Future<void>.delayed(Duration.zero);
    for (final sample in [(8, 120.0), (10, 140.0), (12, 150.0)]) {
      backends.single.events.add(
        PlaybackUpdate(position: Duration(seconds: sample.$1)),
      );
      analyzer.jobs.last.completion.complete(sample.$2);
      await Future<void>.delayed(Duration.zero);
    }
    expect(tempo.bpm, 140);
    await playback.playTrack(track);
    expect(tempo.bpm, isNull);
    analyzer.jobs.last.completion.complete(90);
    await Future<void>.delayed(Duration.zero);
    expect(tempo.bpm, 90);
    await tempo.retire();
    tempo.dispose();
    await playback.retire();
    playback.dispose();
  });

  test(
    'refreshes the current segment and supersedes seeks and paused work',
    () async {
      final backend = FakePlaybackBackend();
      final playback = PlaybackController(() async => backend);
      final analyzer = _Analyzer();
      final tempo = PlaybackTempo(playback, analyzer);
      await playback.playTrack(
        const PlaybackTrack(path: 'variable.wav', title: 'Variable'),
      );
      analyzer.jobs.single.completion.complete(90);
      await Future<void>.delayed(Duration.zero);
      expect(tempo.bpm, 90);
      backend.events.add(const PlaybackUpdate(position: Duration(seconds: 4)));
      expect(analyzer.jobs, hasLength(1));
      backend.events.add(const PlaybackUpdate(position: Duration(seconds: 8)));
      expect(analyzer.starts.last, const Duration(seconds: 2));
      analyzer.jobs.last.completion.complete(100);
      await Future<void>.delayed(Duration.zero);
      expect(tempo.bpm, 90);
      backend.events.add(const PlaybackUpdate(position: Duration(seconds: 10)));
      analyzer.jobs.last.completion.complete(300);
      await Future<void>.delayed(Duration.zero);
      expect(tempo.bpm, 100);

      backend.events.add(const PlaybackUpdate(position: Duration(seconds: 12)));
      final obsolete = analyzer.jobs.last;
      await playback.seek(const Duration(seconds: 80));
      expect(obsolete.cancelled, isTrue);
      expect(tempo.bpm, isNull);
      obsolete.completion.complete(200);
      await Future<void>.delayed(Duration.zero);
      expect(analyzer.starts.last, const Duration(seconds: 74));
      expect(tempo.bpm, isNull);
      final seek = analyzer.jobs.last;
      seek.kicks = [const PlaybackKick(6.2, .33, 1)];
      seek.phrasing = const PlaybackPhrasing([]);
      await playback.seek(const Duration(seconds: 40));
      expect(seek.cancelled, isTrue);
      seek.completion.complete(180);
      await Future<void>.delayed(Duration.zero);
      expect(analyzer.starts.last, const Duration(seconds: 34));
      expect(tempo.kicks, isEmpty);
      expect(tempo.phrasing, isNull);
      analyzer.jobs.last.phrasing = const PlaybackPhrasing([]);
      analyzer.jobs.last.kicks = [const PlaybackKick(6.4, .33, .8)];
      analyzer.jobs.last.completion.complete(120);
      await Future<void>.delayed(Duration.zero);
      expect(tempo.bpm, 120);
      expect(tempo.kicks.single.time, closeTo(40.4, 1e-6));
      expect(tempo.phrasing?.start, 34);

      backend.events.add(const PlaybackUpdate(position: Duration(seconds: 42)));
      final paused = analyzer.jobs.last;
      await playback.togglePlaying();
      expect(paused.cancelled, isTrue);
      paused.completion.complete(170);
      await Future<void>.delayed(Duration.zero);
      expect(tempo.bpm, 120);
      final count = analyzer.jobs.length;
      backend.events.add(const PlaybackUpdate(position: Duration(seconds: 44)));
      expect(analyzer.jobs, hasLength(count));
      await playback.togglePlaying();
      expect(analyzer.starts.last, const Duration(seconds: 38));
      analyzer.jobs.last.completion.complete(130);
      await Future<void>.delayed(Duration.zero);
      expect(tempo.bpm, 120);
      backend.events.add(const PlaybackUpdate(position: Duration(seconds: 46)));
      analyzer.jobs.last.completion.complete(140);
      await Future<void>.delayed(Duration.zero);
      expect(tempo.bpm, 130);
      backend.events.add(const PlaybackUpdate(position: Duration(seconds: 48)));
      analyzer.jobs.last.completion.complete(null);
      await Future<void>.delayed(Duration.zero);
      expect(tempo.bpm, 130);
      backend.events.add(const PlaybackUpdate(position: Duration(seconds: 50)));
      analyzer.jobs.last.completion.complete(null);
      await Future<void>.delayed(Duration.zero);
      expect(tempo.bpm, isNull);
      backend.events.add(
        const PlaybackUpdate(
          position: Duration(seconds: 179),
          duration: Duration(milliseconds: 180650),
        ),
      );
      expect(analyzer.starts.last, const Duration(milliseconds: 168650));
      analyzer.jobs.last.completion.complete(140);
      await Future<void>.delayed(Duration.zero);
      final atEnd = analyzer.jobs.length;
      backend.events.add(
        const PlaybackUpdate(position: Duration(milliseconds: 179500)),
      );
      expect(analyzer.jobs, hasLength(atEnd));
      expect(tempo.bpm, 140);
      await tempo.retire();
      tempo.dispose();
      await playback.retire();
      playback.dispose();
    },
  );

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
  final starts = <Duration>[];
  final jobs = <_Analysis>[];

  @override
  TempoAnalysis analyze(
    String path, {
    required Duration start,
    required Duration length,
  }) {
    paths.add(path);
    starts.add(start);
    final job = _Analysis();
    jobs.add(job);
    return job;
  }
}

class _Analysis implements TempoAnalysis {
  final completion = Completer<double?>();
  List<PlaybackKick> kicks = const [];
  PlaybackPhrasing? phrasing;
  bool cancelled = false;
  @override
  Future<TempoEstimate?> get result => completion.future.then(
    (bpm) => TempoEstimate(bpm, kicks: kicks, phrasing: phrasing),
  );
  @override
  void cancel() {
    cancelled = true;
  }
}
