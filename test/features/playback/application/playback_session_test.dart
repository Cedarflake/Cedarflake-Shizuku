import 'dart:async';
import 'dart:math';

import 'package:cedarflake_shizuku/features/playback/application/ports/playback_backend.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_controller.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_session.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_queue.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_state.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_playback_backend.dart';

PlaybackTrack _track(int id) =>
    PlaybackTrack(id: id, path: 'track-$id.flac', title: 'Track $id');

class _CatalogChanges extends ChangeNotifier {
  bool get observed => hasListeners;
}

class _Harness {
  _Harness({PlaybackTrack Function(PlaybackTrack)? resolveTrack}) {
    playback = PlaybackController(() async {
      final backend = FakePlaybackBackend();
      backend.onOpen = () async {
        final failure = failures[backend.opened.single];
        if (failure != null) throw PlaybackBackendException(failure);
      };
      backends.add(backend);
      return backend;
    });
    session = PlaybackSession(
      playback,
      random: Random(19),
      resolveTrack: resolveTrack,
    );
    addTearDown(() async {
      await session.retire();
      session.dispose();
      playback.dispose();
    });
  }

  late final PlaybackController playback;
  late final PlaybackSession session;
  final backends = <FakePlaybackBackend>[];
  final failures = <String, PlaybackFailure>{};

  List<String> get opened =>
      backends.expand((backend) => backend.opened).toList();
  FakePlaybackBackend get active => backends.last;

  bool playing(PlaybackTrack track) =>
      playback.snapshot.track == track &&
      playback.snapshot.phase == PlaybackPhase.playing;
}

Future<void> _until(bool Function() condition) async {
  for (var i = 0; i < 30 && !condition(); i++) {
    await Future<void>.delayed(Duration.zero);
  }
  expect(condition(), isTrue);
}

void main() {
  test('disposing a session releases its catalog subscription without a prior shutdown', () async {
    final catalog = _CatalogChanges();
    final player = PlaybackController(() async => FakePlaybackBackend());
    final session = PlaybackSession(player, catalogChanges: catalog);
    addTearDown(() async {
      await player.retire();
      player.dispose();
      catalog.dispose();
    });
    expect(catalog.observed, isTrue);
    session.dispose();
    expect(catalog.observed, isFalse);
  });

  test(
    'the originating list follows a shuffled and edited queue through replay',
    () async {
      final h = _Harness();
      final session = h.session;
      const own = QueueSource('playlist/7'), other = QueueSource('playlist/8');
      final songs = List.generate(5, _track);
      CollectionAction action([QueueSource key = own]) =>
          session.collectionAction(key, available: true);

      expect(
        session.collectionAction(own, available: false),
        CollectionAction.unavailable,
      );
      final ready = Completer<List<PlaybackTrack>>();
      final opening = session.playCollection(
        () => ready.future,
        selected: songs[1],
        origin: 'Mix',
        source: own,
        shuffle: true,
      );
      expect(action(), CollectionAction.opening);
      expect(action(other), CollectionAction.start);
      ready.complete(songs);
      await opening;
      session.reorder(4, 1);
      session.playNext(songs.last);
      final order = session.snapshot.entries;
      await session.next();
      h.active.events.add(const PlaybackUpdate(position: Duration(seconds: 7)));
      expect(action(), CollectionAction.pause);
      await session.togglePlaying();
      expect(action(), CollectionAction.resume);
      expect(action(other), CollectionAction.start);

      final otherWindow = _Harness();
      expect(otherWindow.session.restore(session.checkpoint()!), isTrue);
      expect(
        otherWindow.session.collectionAction(own, available: true),
        CollectionAction.resume,
      );
      await otherWindow.session.togglePlaying();
      expect(otherWindow.active.seeks, [const Duration(seconds: 7)]);
      expect(otherWindow.session.currentIndex, 1);

      await session.playEntry(order.last.id);
      h.active.events.add(const PlaybackUpdate(completed: true));
      await _until(() => action() == CollectionAction.replay);
      await session.replayQueue();
      expect(session.snapshot.shuffle, isTrue);
      expect(session.snapshot.entries, same(order));
      expect(session.currentIndex, 0);
      expect(session.canPrevious, isFalse);
      expect(h.playing(order.first.track), isTrue);
      session.clear();
      expect(action(), CollectionAction.start);
      session.append(songs.first);
      expect(action(), CollectionAction.start);
      await session.playCollection(
        () async => songs,
        selected: songs.first,
        origin: 'Mix',
        source: other,
      );
      expect(action(), CollectionAction.start);
      expect(action(other), CollectionAction.pause);
      await session.playTrack(songs.first, temporary: true);
      expect(action(other), CollectionAction.start);
    },
  );

  test(
    'relative seeks accumulate and a paused end never selects the next track',
    () async {
      final a = _track(1);
      final b = _track(2);
      final backend = FakePlaybackBackend();
      final player = PlaybackController(() async => backend);
      final session = PlaybackSession(player);
      addTearDown(() async {
        await session.retire();
        session.dispose();
        player.dispose();
      });
      await session.playCollection(() async => [a, b], selected: a);
      await session.togglePlaying();
      const step = Duration(seconds: 15);
      final gate = Completer<void>();
      backend.onSeek = () => gate.future;
      final work = player.seekBy(step);
      unawaited(player.seekBy(step));
      gate.complete();
      await work;
      expect(player.snapshot.position, step * 2);
      await player.seekBy(-step * 3);
      expect(player.snapshot.position, Duration.zero);
      await player.seekBy(const Duration(minutes: 3));
      backend.events.add(
        const PlaybackUpdate(completed: true, position: Duration(seconds: 1)),
      );
      await Future<void>.delayed(Duration.zero);
      expect(player.snapshot.position, player.snapshot.duration);
      expect(player.snapshot.phase, PlaybackPhase.paused);
      expect(session.currentIndex, 0);
      await session.togglePlaying();
      expect(backend.seeks.last, Duration.zero);
      expect(player.snapshot.track, a);
      expect(player.snapshot.phase, PlaybackPhase.playing);
    },
  );

  test('play from a lyric starts only at the latest target and respects a later pause', () async {
    final h = _Harness();
    final song = _track(1);
    await h.session.playTrack(song);
    await h.session.togglePlaying();
    final backend = h.active;
    final gate = Completer<void>();
    backend.onSeek = () => gate.future;
    final starts = <Duration>[];
    backend.onPlaying = () async {
      if (backend.playing.last) starts.add(backend.seeks.last);
    };
    final first = h.session.playFrom(const Duration(seconds: 10));
    const target = Duration(seconds: 35);
    final second = h.session.playFrom(target);
    gate.complete();
    await Future.wait([first, second]);
    expect(starts, [target]);
    expect(h.playing(song), isTrue);

    await h.session.playFrom(const Duration(seconds: 45));
    expect(h.playback.snapshot.position, const Duration(seconds: 45));
    expect(backend.playing, [true, false, true]);
    await h.session.togglePlaying();
    final jumping = h.session.playFrom(target);
    final pause = h.session.togglePlaying();
    await Future.wait([jumping, pause]);
    expect(h.playback.snapshot.phase, PlaybackPhase.paused);
    expect(starts, [target]);

    final restored = _Harness();
    expect(restored.session.restore(h.session.checkpoint()!), isTrue);
    expect(restored.backends, isEmpty);
    const selected = Duration(seconds: 50);
    await restored.session.playFrom(selected);
    expect(restored.active.seeks, [selected]);
    expect(restored.playing(song), isTrue);
  });

  test(
    'completion during a seek survives a late volume write failure',
    () async {
      final h = _Harness();
      final songs = [_track(1), _track(2)];
      await h.session.playCollection(() async => songs, selected: songs.first);
      final seeking = Completer<void>();
      final gate = Completer<void>();
      h.active.onSeek = () {
        seeking.complete();
        return gate.future;
      };
      final seek = h.playback.seek(h.playback.snapshot.duration);
      await seeking.future;
      final first = h.active;
      first.onVolume = () async => throw StateError('Old output has ended');
      final volume = h.playback.setVolume(.4);
      first.events.add(const PlaybackUpdate(completed: true));
      gate.complete();
      await Future.wait([seek, volume]);
      expect(h.playback.snapshot.failure, isNull);
      expect(h.playing(songs.last), isTrue);
      expect(h.session.currentIndex, 1);
      expect(h.active.volumes.last, .4);
    },
  );

  test(
    'previous prefers visits then steps back from a mid-list selection',
    () async {
      final h = _Harness();
      final tracks = List.generate(5, _track);
      await h.session.playCollection(() async => tracks, selected: tracks[2]);
      expect(h.session.currentIndex, 2);
      expect(h.session.canPrevious, isTrue);
      await h.session.playEntry(h.session.snapshot.entries.last.id);
      await h.session.previous();
      expect(h.playing(tracks[2]), isTrue);

      final first = h.session.previous();
      expect(h.session.currentIndex, 1);
      await h.session.previous();
      await first;
      expect(h.playing(tracks.first), isTrue);
      expect(h.session.canPrevious, isFalse);
    },
  );

  for (final failure in [
    PlaybackFailure.missingFile,
    PlaybackFailure.invalidMedia,
  ]) {
    test('previous keeps moving backwards after $failure', () async {
      final h = _Harness();
      final tracks = List.generate(4, _track);
      h.failures[tracks[2].path] = failure;
      h.failures[tracks[1].path] = failure;
      await h.session.playCollection(() async => tracks, selected: tracks.last);
      await h.session.previous();
      await _until(() => h.playing(tracks.first));
      expect(h.opened, tracks.reversed.map((t) => t.path));
      expect(h.session.snapshot.skippedCount, 2);
      expect(h.session.canPrevious, isFalse);
      h.active.events.add(const PlaybackUpdate(completed: true));
      await _until(() => h.playing(tracks.last));
    });
  }

  test(
    'a missing visit falls back from the original cursor, not the failed visit',
    () async {
      final h = _Harness();
      final tracks = List.generate(3, _track);
      await h.session.playCollection(() async => tracks, selected: tracks.last);
      await h.session.playEntry(h.session.snapshot.entries[1].id);
      h.failures[tracks.last.path] = PlaybackFailure.missingFile;
      await h.session.previous();
      await _until(() => h.playing(tracks.first));
      expect(h.session.canPrevious, isFalse);
    },
  );

  test(
    'previous counts each offline occurrence once across a failed open',
    () async {
      final h = _Harness();
      final a = _track(1), missing = _track(2), d = _track(4);
      const offline = PlaybackTrack(
        path: 'offline.wav',
        title: 'Offline',
        unavailable: true,
      );
      h.failures[missing.path] = PlaybackFailure.missingFile;
      await h.session.playCollection(
        () async => [a, missing, offline, offline, d],
        selected: d,
      );
      await h.session.previous();
      await _until(() => h.playing(a));
      expect(h.opened, [d.path, missing.path, a.path]);
      expect(h.session.snapshot.skippedCount, 3);
      expect(h.session.snapshot.lastSkipped, missing);
    },
  );

  test(
    'navigation skips whole offline ranges and rechecks a returning source',
    () async {
      var online = false;
      final h = _Harness(
        resolveTrack: (track) {
          if (online || track.id != 2) return track;
          return PlaybackTrack(
            id: 2,
            path: track.path,
            title: track.title,
            unavailable: true,
          );
        },
      );
      final a = _track(1), b = _track(2), c = _track(3);
      final tracks = [a, ...List.filled(100, b), c];
      await h.session.playCollection(() async => tracks, selected: c);
      final order = h.session.snapshot.entries;
      await h.session.previous();
      expect(h.playing(a), isTrue);
      expect(h.session.snapshot.skippedCount, 100);
      await h.session.next();
      expect(h.playing(c), isTrue);
      expect(h.opened, [c.path, a.path, c.path]);
      expect(h.session.snapshot.entries, same(order));
      expect(h.session.snapshot.skippedCount, 100);
      await h.session.previous();
      online = true;
      await h.session.next();
      expect(h.playing(b), isTrue);
      expect(h.session.currentIndex, 1);
      expect(h.session.snapshot.skippedCount, 0);
    },
  );

  test(
    'automatic advance skips known offline items but stops on output failure',
    () async {
      final h = _Harness();
      final a = _track(0), c = _track(2), d = _track(3);
      const offline = PlaybackTrack(
        path: 'offline.wav',
        title: 'Offline',
        unavailable: true,
      );
      h.failures[c.path] = PlaybackFailure.output;
      await h.session.playCollection(
        () async => [a, offline, c, d],
        selected: a,
      );
      h.active.events.add(const PlaybackUpdate(completed: true));
      await _until(() => h.playback.snapshot.failure == PlaybackFailure.output);
      expect(h.opened, [a.path, c.path]);
      expect(h.session.snapshot.skippedCount, 1);
      expect(h.session.snapshot.lastSkipped, offline);
    },
  );

  test(
    'an unavailable tail stops after one probe and remains retryable',
    () async {
      final h = _Harness();
      final a = _track(0);
      const offline = PlaybackTrack(
        path: 'offline.wav',
        title: 'Offline',
        unavailable: true,
      );
      h.failures[offline.path] = PlaybackFailure.missingFile;
      await h.session.playCollection(
        () async => [a, ...List.filled(100, offline)],
        selected: a,
      );
      await h.session.next();
      await _until(() => h.session.snapshot.exhausted);
      expect(h.opened, [a.path, offline.path]);
      expect(h.session.snapshot.skippedCount, 100);
      h.failures.clear();
      await h.session.retry();
      expect(h.playing(offline), isTrue);
      expect(h.session.snapshot.entries, hasLength(101));
    },
  );

  test(
    'a system pause during an invalid open cannot start the following song',
    () async {
      final started = Completer<void>(), release = Completer<void>();
      final backend = FakePlaybackBackend()
        ..onOpen = () async {
          started.complete();
          await release.future;
          throw const PlaybackBackendException(PlaybackFailure.missingFile);
        };
      var created = 0;
      final player = PlaybackController(
        () async => ++created == 1 ? backend : FakePlaybackBackend(),
      );
      final session = PlaybackSession(player);
      addTearDown(() async {
        if (!release.isCompleted) release.complete();
        await session.retire();
        session.dispose();
        player.dispose();
      });
      final tracks = List.generate(2, _track);
      final opening = session.playCollection(
        () async => tracks,
        selected: tracks.first,
      );
      await started.future;
      final pause = session.toggleOrRetry();
      release.complete();
      await Future.wait([opening, pause]);
      await Future<void>.delayed(Duration.zero);
      expect(created, 1);
      expect(player.snapshot.playWhenReady, isFalse);
      expect(player.snapshot.failure, PlaybackFailure.missingFile);
    },
  );

  test(
    'completion crosses browser pages and consumes duplicate entries once',
    () async {
      final h = _Harness();
      final tracks = List.generate(102, _track);
      tracks[100] = tracks[99];
      await h.session.playCollection(() async => tracks, selected: tracks[99]);
      final firstId = h.session.snapshot.entries[99].id;
      final duplicateId = h.session.snapshot.entries[100].id;
      expect(firstId, isNot(duplicateId));

      h.active.events.add(const PlaybackUpdate(completed: true));
      h.active.events.add(const PlaybackUpdate(completed: true));
      await _until(
        () =>
            h.session.snapshot.currentId == duplicateId &&
            h.playing(tracks[100]),
      );
      expect(h.opened, [tracks[99].path, tracks[100].path]);

      var notifications = 0;
      h.session.addListener(() => notifications++);
      h.active.events.add(const PlaybackUpdate(position: Duration(seconds: 3)));
      h.active.events.add(
        const PlaybackUpdate(buffering: true, playing: false),
      );
      h.active.events.add(
        const PlaybackUpdate(buffering: false, playing: true),
      );
      expect(notifications, 0);

      h.active.events.add(const PlaybackUpdate(completed: true));
      await _until(() => h.playing(tracks[101]));
      expect(h.session.canNext, isFalse);
      expect(h.session.canPrevious, isTrue);
    },
  );

  test(
    'repeat-one restarts naturally but a user seek cancels queued completion',
    () async {
      final h = _Harness();
      final tracks = List.generate(2, _track);
      h.session.cycleRepeat();
      h.session.cycleRepeat();
      await h.session.playCollection(
        () async => tracks,
        selected: tracks.first,
      );
      final entryId = h.session.snapshot.currentId;
      h.active.events.add(const PlaybackUpdate(completed: true));
      h.active.events.add(const PlaybackUpdate(completed: true));
      await _until(() => h.backends.length == 2 && h.playing(tracks.first));
      expect(h.session.snapshot.currentId, entryId);
      expect(h.opened, [tracks.first.path, tracks.first.path]);

      h.active.events.add(const PlaybackUpdate(completed: true));
      await h.playback.seek(const Duration(seconds: 20));
      await Future<void>.delayed(Duration.zero);
      expect(h.backends.length, 2);
      expect(h.session.snapshot.currentId, entryId);
      expect(h.playback.snapshot.position, const Duration(seconds: 20));
      await h.session.next();
      expect(h.playing(tracks.last), isTrue);
    },
  );

  test(
    'collection retry recovers and a newer selection invalidates that retry',
    () async {
      final h = _Harness();
      final tracks = List.generate(2, _track);
      final external = _track(9);
      final delayed = Completer<List<PlaybackTrack>>();
      var reads = 0;
      Future<List<PlaybackTrack>> load() async {
        reads++;
        if (reads == 1 || reads == 3) throw StateError('catalog unavailable');
        if (reads == 4) return delayed.future;
        return tracks;
      }

      await h.session.playCollection(load, selected: tracks.last);
      expect(h.session.snapshot.failure, QueueFailure.load);
      await h.session.retryCollection();
      expect(h.playing(tracks.last), isTrue);
      expect(h.session.snapshot.failure, isNull);
      await h.session.playCollection(load, selected: tracks.first);
      final retry = h.session.retryCollection();
      await h.session.playTrack(external);
      delayed.complete(tracks);
      await retry;
      await h.session.retryCollection();
      expect(reads, 4);
      expect(h.playing(external), isTrue);
      expect(h.session.snapshot.entries.single.track, external);
    },
  );
  test(
    'late collections cannot replace external selection or queue edits',
    () async {
      final h = _Harness();
      final a = _track(1);
      final b = _track(2);
      final external = _track(9);
      await h.session.playTrack(a);
      final firstLoad = Completer<List<PlaybackTrack>>();
      final first = h.session.playCollection(
        () => firstLoad.future,
        selected: b,
      );
      await h.session.playTrack(external);
      firstLoad.complete([a, b]);
      await first;
      expect(h.session.snapshot.entries.single.track, external);
      expect(h.playing(external), isTrue);

      final secondLoad = Completer<List<PlaybackTrack>>();
      final second = h.session.playCollection(
        () => secondLoad.future,
        selected: a,
      );
      h.session.append(b);
      secondLoad.complete([a]);
      await second;
      expect(h.session.snapshot.entries.map((entry) => entry.track), [
        external,
        b,
      ]);
      expect(h.opened, [a.path, external.path]);
    },
  );

  test(
    'collection failure and admission limit preserve current audio and queue',
    () async {
      final h = _Harness();
      final a = _track(1);
      await h.session.playTrack(a);
      final entryId = h.session.snapshot.currentId;
      await h.session.playCollection(
        () => Future<List<PlaybackTrack>>.error(StateError('read failed')),
        selected: a,
      );
      expect(h.session.snapshot.failure, QueueFailure.load);
      await h.session.playCollection(
        () async => List.filled(QueueSnapshot.maxEntries + 1, a),
        selected: a,
      );
      expect(h.session.snapshot.failure, QueueFailure.limit);
      await h.session.retryCollection();
      expect(h.opened, [a.path]);
      expect(h.session.snapshot.currentId, entryId);
      expect(h.session.snapshot.entries.single.track, a);
      expect(h.playing(a), isTrue);
      expect(h.active.closeCalls, 0);
    },
  );

  test(
    'remove and clear detach audio without repeat-one resurrecting it',
    () async {
      final h = _Harness();
      final tracks = List.generate(3, _track);
      await h.session.playCollection(() async => tracks, selected: tracks[1]);
      h.session.cycleRepeat();
      h.session.cycleRepeat();
      expect(h.session.snapshot.repeat, PlaybackRepeatMode.one);
      h.session.remove(h.session.snapshot.currentId!);
      expect(h.session.snapshot.currentId, isNull);
      expect(h.session.currentIndex, isNull);
      expect(h.session.canPrevious, isTrue);
      expect(h.playing(tracks[1]), isTrue);
      expect(h.active.closeCalls, 0);

      h.active.events.add(const PlaybackUpdate(completed: true));
      await _until(() => h.playing(tracks[2]));
      h.session.clear();
      expect(h.session.canPrevious, isFalse);
      expect(h.playing(tracks[2]), isTrue);
      expect(h.active.closeCalls, 0);
      h.active.events.add(const PlaybackUpdate(completed: true));
      await Future<void>.delayed(Duration.zero);
      expect(h.playback.snapshot.phase, PlaybackPhase.completed);
      expect(h.opened, [tracks[1].path, tracks[2].path]);
      expect(h.session.snapshot.entries, isEmpty);
    },
  );

  test(
    'shuffle, play-next and reorder use displayed order; previous uses visits',
    () async {
      final h = _Harness();
      final tracks = List.generate(6, _track);
      await h.session.playCollection(
        () async => tracks,
        selected: tracks.first,
      );
      final ids = h.session.snapshot.entries.map((entry) => entry.id).toSet();
      final currentId = h.session.snapshot.currentId;
      h.session.toggleShuffle();
      expect(h.session.snapshot.currentId, currentId);
      expect(h.session.snapshot.entries.map((entry) => entry.id).toSet(), ids);

      final inserted = _track(99);
      h.session.playNext(inserted);
      h.session.toggleShuffle();
      expect(h.session.snapshot.entries[1].track, inserted);
      h.session.toggleShuffle();
      expect(h.session.snapshot.entries[1].track, inserted);
      await h.session.next();
      expect(h.playing(inserted), isTrue);
      final upcoming = h.session.snapshot.entries[2].track;
      await h.session.next();
      expect(h.playing(upcoming), isTrue);
      await h.session.previous();
      expect(h.playing(inserted), isTrue);
      await h.session.previous();
      expect(h.playing(tracks.first), isTrue);

      final lastIndex = h.session.snapshot.entries.length - 1;
      final reordered = h.session.snapshot.entries[lastIndex];
      h.session.reorder(lastIndex, 1);
      await h.session.next();
      expect(h.session.snapshot.currentId, reordered.id);
      expect(h.playing(reordered.track), isTrue);
    },
  );

  test(
    'media failures skip to playable entry and explicit retry repairs its mark',
    () async {
      final h = _Harness();
      final tracks = List.generate(3, _track);
      h.failures[tracks[0].path] = PlaybackFailure.missingFile;
      h.failures[tracks[1].path] = PlaybackFailure.invalidMedia;
      await h.session.playCollection(
        () async => tracks,
        selected: tracks.first,
      );
      await _until(() => h.playing(tracks.last));
      final entries = h.session.snapshot.entries;
      expect(h.session.snapshot.failedIds, {entries[0].id, entries[1].id});
      expect(h.session.snapshot.skippedCount, 2);
      expect(h.session.canPrevious, isFalse);
      expect(h.session.snapshot.lastSkipped, tracks[1]);
      expect(h.session.snapshot.exhausted, isFalse);
      expect(h.opened, tracks.map((track) => track.path));

      h.failures.clear();
      await h.session.playEntry(entries[0].id);
      expect(h.playing(tracks[0]), isTrue);
      expect(h.session.snapshot.failedIds, {entries[1].id});
    },
  );

  for (final repeat in [PlaybackRepeatMode.all, PlaybackRepeatMode.one]) {
    test(
      'all media failures stop finitely in $repeat and retry can recover',
      () async {
        final h = _Harness();
        final tracks = List.generate(3, _track);
        for (var i = 0; i < repeat.index; i++) {
          h.session.cycleRepeat();
        }
        h.failures.addEntries(
          tracks.map(
            (track) => MapEntry(track.path, PlaybackFailure.invalidMedia),
          ),
        );
        await h.session.playCollection(
          () async => tracks,
          selected: tracks.first,
        );
        await _until(() => h.session.snapshot.exhausted && h.active.closed);
        expect(h.opened, tracks.map((track) => track.path));
        expect(h.session.snapshot.failedIds.length, 3);
        h.session.dismissNotice();
        h.session.cycleRepeat();
        expect(h.session.snapshot.exhausted, isTrue);

        h.failures.clear();
        await h.session.retry();
        expect(h.playing(tracks.first), isTrue);
        expect(h.session.snapshot.exhausted, isFalse);
        expect(h.session.snapshot.failedIds, isEmpty);
      },
    );
  }

  test(
    'output failures stop without treating later files as invalid',
    () async {
      final h = _Harness();
      final tracks = List.generate(3, _track);
      h.failures[tracks.first.path] = PlaybackFailure.output;
      final observedFailures = <PlaybackFailure>[];
      h.session.addListener(() {
        if (h.playback.snapshot.failure case final failure?) {
          observedFailures.add(failure);
        }
      });
      await h.session.playCollection(
        () async => tracks,
        selected: tracks.first,
      );
      await _until(() => h.active.closed);
      expect(h.playback.snapshot.failure, PlaybackFailure.output);
      await h.playback.setVolume(0.4);
      expect(observedFailures, [PlaybackFailure.output]);
      expect(h.opened, [tracks.first.path]);
      expect(h.session.snapshot.skippedCount, 0);
      expect(h.session.snapshot.failedIds, isEmpty);
      expect(h.session.snapshot.exhausted, isFalse);
    },
  );

  test(
    'manual replacement wins while automatic advance is joining old audio',
    () async {
      final h = _Harness();
      final tracks = List.generate(3, _track);
      await h.session.playCollection(
        () async => tracks,
        selected: tracks.first,
      );
      final release = Completer<void>();
      addTearDown(() {
        if (!release.isCompleted) release.complete();
      });
      final old = h.active;
      old.onClose = () => release.future;
      old.events.add(const PlaybackUpdate(completed: true));
      await _until(
        () => h.playback.snapshot.track == tracks[1] && old.closeCalls == 1,
      );
      final replacement = h.session.playTrack(tracks[2]);
      release.complete();
      await replacement;
      expect(h.playing(tracks[2]), isTrue);
      expect(h.session.snapshot.entries.single.track, tracks[2]);
      expect(h.opened, [tracks[0].path, tracks[2].path]);
    },
  );

  test(
    'a reentrant selection cannot be overwritten by the notifying selection',
    () async {
      final h = _Harness();
      final tracks = List.generate(2, _track);
      var redirected = false;
      h.session.addListener(() {
        final state = h.session.snapshot;
        if (!redirected &&
            state.entries.length == 2 &&
            state.currentId == state.entries.first.id) {
          redirected = true;
          unawaited(h.session.playEntry(state.entries.last.id));
        }
      });
      await h.session.playCollection(
        () async => tracks,
        selected: tracks.first,
      );
      await _until(() => h.playing(tracks.last));
      expect(h.session.snapshot.currentId, h.session.snapshot.entries.last.id);
      expect(h.opened, [tracks.last.path]);
    },
  );

  test(
    'retirement cancels queued completion and failed cleanup remains retryable',
    () async {
      final h = _Harness();
      final tracks = List.generate(2, _track);
      await h.session.playCollection(
        () async => tracks,
        selected: tracks.first,
      );
      h.active.onClose = () async {
        if (h.active.closeCalls == 1) throw StateError('close failed');
      };
      h.active.events.add(const PlaybackUpdate(completed: true));
      await expectLater(h.session.retire(), throwsStateError);
      await h.session.next();
      await h.session.playTrack(tracks.last);
      expect(h.session.isRetiring, isTrue);
      expect(h.opened, [tracks.first.path]);
      await h.session.retire();
      expect(h.active.closeCalls, 2);
      expect(h.active.closed, isTrue);
    },
  );
}
