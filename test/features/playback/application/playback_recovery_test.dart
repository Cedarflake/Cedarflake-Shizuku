import 'dart:async';
import 'dart:io';

import 'package:cedarflake_shizuku/app/activation/activation_controller.dart';
import 'package:cedarflake_shizuku/app/library_playback.dart';
import 'package:cedarflake_shizuku/features/library/adapters/catalog/library_schema.dart';
import 'package:cedarflake_shizuku/features/library/adapters/catalog/sqlite_library_gateway.dart';
import 'package:cedarflake_shizuku/features/playback/application/listening/listening_history.dart';
import 'package:cedarflake_shizuku/features/playback/application/ports/playback_backend.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_controller.dart';
import 'package:cedarflake_shizuku/features/playback/application/listening/playback_recovery.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_session.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_checkpoint.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../../../support/fake_playback_backend.dart';

class _Player {
  _Player() {
    playback = PlaybackController(() async {
      final engine = FakePlaybackBackend();
      engines.add(engine);
      engine.onOpen = () async {
        if (missing) {
          throw const PlaybackBackendException(PlaybackFailure.missingFile);
        }
      };
      return engine;
    });
    session = PlaybackSession(
      playback,
      listeningClock: () => now,
      onListened: history.record,
    );
    recovery = PlaybackRecovery(session);
    addTearDown(close);
  }

  Duration now = Duration.zero;
  final history = ListeningHistory();
  late final PlaybackController playback;
  late final PlaybackSession session;
  late final PlaybackRecovery recovery;
  final engines = <FakePlaybackBackend>[];
  bool missing = false;
  SqliteLibraryGateway? gateway;
  bool closed = false;

  Future<void> open(String path) async {
    gateway = await SqliteLibraryGateway.open(path);
    history.connect(gateway!);
    await recovery.connect(gateway!);
  }

  Future<void> close() async {
    if (closed) return;
    closed = true;
    await recovery.close();
    await history.close();
    await session.retire();
    session.dispose();
    playback.dispose();
    await gateway?.close();
  }
}

class _SlowStore implements PlaybackResumeStore {
  final read = Completer<PlaybackCheckpoint?>();
  final firstWrite = Completer<void>();
  final started = Completer<void>();
  final cursors = <PlaybackCursor>[];
  final orders = <PlaybackOrder?>[];
  Completer<void>? nextSave;
  int failedWrites = 0;

  @override
  Future<PlaybackCheckpoint?> readPlayback() => read.future;

  @override
  Future<void> savePlayback(
    PlaybackCursor cursor, {
    PlaybackOrder? order,
  }) async {
    if (failedWrites > 0) {
      failedWrites--;
      throw StateError('Rejected playback write');
    }
    orders.add(order);
    cursors.add(cursor);
    nextSave?.complete();
    nextSave = null;
    if (!started.isCompleted) {
      started.complete();
      await firstWrite.future;
    }
  }
}

void main() {
  late Directory directory;
  late String path;
  const progress = Duration(seconds: 37, milliseconds: 456);
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('shizuku-checkpoint-');
    addTearDown(() => directory.delete(recursive: true));
    path = p.join(directory.path, 'library.sqlite');
    final db = sqlite3.open(path);
    try {
      // Start from the shipped catalog before the additive resume tables.
      db.execute(librarySchema);
      db.execute(
        "INSERT INTO sources(id,path,path_key,state) VALUES(1,'music','music','complete')",
      );
      for (final name in ['A', 'B', 'C', 'D']) {
        db.execute(
          'INSERT INTO tracks(source_id,path,path_key,title,size,modified) VALUES(1,?,?,?,1,1)',
          ['$name.wav', name, name],
        );
      }
    } finally {
      db.close();
    }
  });

  test('listen time excludes pauses, stalls and seeks, then survives a paused restart', () async {
    final first = _Player();
    await first.open(directory.path);
    final song = (await first.gateway!.snapshot()).tracks.first;
    await first.session.playTrack(libraryPlaybackTrack(song));
    first.now += const Duration(seconds: 2);
    await first.session.togglePlaying();
    first.now += const Duration(minutes: 10);
    await first.session.togglePlaying();
    first.now += const Duration(seconds: 2);
    first.engines.last.events.add(const PlaybackUpdate(buffering: true));
    first.now += const Duration(minutes: 5);
    first.engines.last.events.add(const PlaybackUpdate(buffering: false));
    await first.playback.seek(const Duration(seconds: 120));
    expect((await first.gateway!.snapshot()).history, isEmpty);
    first.now += const Duration(seconds: 1);
    await first.session.togglePlaying();
    await first.close();

    final second = _Player();
    await second.open(directory.path);
    final recent = (await second.gateway!.snapshot()).history[song.id]!;
    expect(recent.lastPlayed, isNotNull);
    expect(recent.plays, 0);
    await second.session.togglePlaying();
    await second.playback.seek(Duration.zero);
    second.now += const Duration(seconds: 85);
    await second.session.togglePlaying();
    await second.close();

    final third = _Player();
    await third.open(directory.path);
    await third.session.togglePlaying();
    third.now += const Duration(seconds: 95);
    await third.session.togglePlaying();
    await third.close();

    final last = _Player();
    await last.open(directory.path);
    final stats = (await last.gateway!.snapshot()).history[song.id]!;
    expect(stats.plays, 1);
    expect(stats.lastPlayed, recent.lastPlayed);
  });

  test('long songs qualify at four minutes and completed short songs count once per pass', () async {
    final player = _Player();
    await player.open(directory.path);
    final songs = (await player.gateway!.snapshot()).tracks;
    await player.session.playTrack(libraryPlaybackTrack(songs.first));
    final events = player.engines.last.events;
    events.add(const PlaybackUpdate(duration: Duration(minutes: 20)));
    player.now += const Duration(minutes: 4);
    events.add(const PlaybackUpdate(position: Duration(minutes: 4)));
    await player.session.playTrack(libraryPlaybackTrack(songs.last));
    final short = player.engines.last.events;
    short.add(
      const PlaybackUpdate(
        duration: Duration(milliseconds: 300),
        completed: true,
      ),
    );
    short.add(const PlaybackUpdate(completed: true));
    await player.session.togglePlaying();
    short.add(const PlaybackUpdate(completed: true));
    await player.close();
    final restored = _Player();
    await restored.open(directory.path);
    final stats = (await restored.gateway!.snapshot()).history;
    expect(stats[songs.first.id]!.plays, 1);
    expect(stats[songs.last.id]!.plays, 2);
    expect(stats[songs.last.id]!.lastPlayed, isNull);
  });

  test('paused restore keeps queue occurrences, history, shuffle and the last position before external opens', () async {
    final first = _Player();
    await first.open(directory.path);
    final songs = (await first.gateway!.snapshot()).tracks
        .map(libraryPlaybackTrack)
        .toList();
    await first.session.playCollection(() async => songs, selected: songs[1]);
    first.session.playNext(songs[1]);
    await first.session.next();
    first.session.toggleShuffle();
    first.session.cycleRepeat();
    first.session.playNext(songs[3]);
    final queue = first.session.snapshot;
    first.engines.last.events.add(const PlaybackUpdate(position: progress));
    final activation = ActivationController(
      session: first.session,
      activateWindow: () {},
      beforeExternal: first.recovery.capture,
    );
    for (final file in ['outside.wav', 'second.wav']) {
      await activation.open(
        ActivationRequest([file], workingDirectory: r'C:\Music'),
      );
    }
    activation.dispose();
    await first.close();

    final restored = _Player();
    await restored.open(directory.path);
    final session = restored.session;
    expect(
      session.snapshot.entries.map((e) => e.id),
      queue.entries.map((e) => e.id),
    );
    expect(session.snapshot.currentId, queue.currentId);
    expect(session.snapshot.shuffle, isTrue);
    expect(session.snapshot.repeat, queue.repeat);
    expect(restored.playback.snapshot.phase, PlaybackPhase.paused);
    expect(restored.playback.snapshot.position, progress);
    await restored.playback.setVolume(.25);
    expect(restored.engines, isEmpty);
    await session.togglePlaying();
    expect(restored.engines.single.seeks, [progress]);
    expect(restored.engines.single.playing, [true]);
    session.toggleShuffle();
    await session.next();
    expect(restored.playback.snapshot.track!.title, 'D');
    await session.previous();
    expect(session.snapshot.currentId, queue.currentId);
    await session.previous();
    expect(session.currentIndex, 1);
    expect(session.snapshot.currentId, isNot(queue.currentId));
  });

  test(
    'offline retry, removal and clearing retain the independent current song',
    () async {
      final first = _Player();
      await first.open(directory.path);
      final songs = (await first.gateway!.snapshot()).tracks
          .map(libraryPlaybackTrack)
          .toList();
      await first.session.playCollection(() async => songs, selected: songs[1]);
      await first.playback.seek(progress);
      await first.close();
      final db = sqlite3.open(path);
      db.execute(
        "UPDATE tracks SET missing=1, path='moved.wav' WHERE title='B'",
      );
      db.close();

      final second = _Player()..missing = true;
      await second.open(directory.path);
      expect(second.playback.snapshot.track!.unavailable, isTrue);
      await second.session.togglePlaying();
      expect(second.playback.snapshot.failure, PlaybackFailure.missingFile);
      expect(second.playback.snapshot.position, progress);
      expect(second.session.currentIndex, 1);
      expect(second.session.canNext, isTrue);
      second.missing = false;
      await second.session.retry();
      expect(second.engines.last.opened, ['moved.wav']);
      expect(second.engines.last.seeks, [progress]);
      second.session.remove(second.session.snapshot.currentId!);
      await second.close();

      final third = _Player();
      await third.open(directory.path);
      expect(third.session.currentIndex, isNull);
      expect(third.playback.snapshot.track!.title, 'B');
      await third.session.next();
      expect(third.playback.snapshot.track!.title, 'C');
      third.session.clear();
      await third.playback.seek(progress);
      await third.close();

      final fourth = _Player();
      await fourth.open(directory.path);
      expect(fourth.session.snapshot.entries, isEmpty);
      expect(fourth.playback.snapshot.track!.title, 'C');
      expect(fourth.playback.snapshot.position, progress);
      await fourth.session.togglePlaying();
      expect(fourth.engines.single.seeks, [progress]);
      expect(fourth.session.snapshot.entries, isEmpty);
    },
  );

  test(
    'startup mode changes do not replace a pending queue with an empty one',
    () async {
      final first = _Player();
      await first.open(directory.path);
      final songs = (await first.gateway!.snapshot()).tracks
          .map(libraryPlaybackTrack)
          .toList();
      await first.session.playCollection(() async => songs, selected: songs[1]);
      await first.playback.seek(progress);
      final slow = _SlowStore();
      final player = _Player();
      final connecting = player.recovery.connect(slow);
      player.session.toggleShuffle();
      player.session.cycleRepeat();
      expect(player.session.checkpoint(), isNull);
      slow.read.complete(first.session.checkpoint());
      slow.firstWrite.complete();
      await connecting;
      expect(player.session.snapshot.entries, hasLength(songs.length));
      expect(player.session.currentIndex, 1);
      expect(player.session.snapshot.shuffle, isTrue);
      expect(
        player.session.snapshot.repeat,
        isNot(first.session.snapshot.repeat),
      );
      expect(player.playback.snapshot.position, progress);
      await player.close();
      expect(slow.orders.last!.entries, hasLength(songs.length));
    },
  );

  test(
    'shutdown retries a rejected final checkpoint with the latest time',
    () async {
      final player = _Player();
      final store = _SlowStore();
      store.read.complete(null);
      await player.recovery.connect(store);
      await player.session.playTrack(
        const PlaybackTrack(path: 'a.wav', title: 'A'),
      );
      await store.started.future;
      await player.playback.seek(progress);
      store.failedWrites = 1;
      final closed = player.recovery.close();
      store.firstWrite.complete();
      expect(await closed, isTrue);
      expect(store.cursors.last.position, progress);
    },
  );

  test('a rejected queue edit retries while playback stays paused', () async {
    final player = _Player();
    final store = _SlowStore();
    store.read.complete(null);
    store.firstWrite.complete();
    try {
      await player.recovery.connect(store);
      await player.session.playTrack(
        const PlaybackTrack(path: 'a.wav', title: 'A'),
      );
      await player.session.togglePlaying();
      await player.playback.seek(progress);
      await Future<void>.delayed(Duration.zero);
      final saved = store.nextSave = Completer<void>();
      store.failedWrites = 1;
      player.session.append(const PlaybackTrack(path: 'b.wav', title: 'B'));
      await Future<void>.delayed(Duration.zero);
      expect(store.failedWrites, 0);
      expect(store.orders.nonNulls.last.entries, hasLength(1));
      await saved.future.timeout(const Duration(seconds: 5));
      expect(store.orders.nonNulls.last.entries, hasLength(2));
      expect(store.cursors.last.position, progress);
      expect(player.playback.snapshot.phase, PlaybackPhase.paused);
    } finally {
      await player.close();
    }
  });

  test(
    'a different file at the same path cannot inherit a saved offset',
    () async {
      final db = sqlite3.open(path);
      db.execute("UPDATE tracks SET file_key='original' WHERE id=1");
      db.close();
      final first = _Player();
      await first.open(directory.path);
      final track = (await first.gateway!.snapshot()).tracks.first;
      await first.session.playTrack(libraryPlaybackTrack(track));
      await first.playback.seek(progress);
      await first.close();

      final changed = sqlite3.open(path);
      changed.execute("UPDATE tracks SET file_key='replacement' WHERE id=1");
      changed.close();
      final player = _Player();
      await player.open(directory.path);
      expect(player.playback.snapshot.position, Duration.zero);
      expect(player.session.currentIndex, 0);
    },
  );

  test(
    'closing during a catalog reconnect flushes the newer session',
    () async {
      final player = _Player();
      await player.open(directory.path);
      final songs = (await player.gateway!.snapshot()).tracks;
      await player.session.playTrack(libraryPlaybackTrack(songs.first));
      final store = _SlowStore();
      final connecting = player.recovery.connect(store);
      await player.playback.seek(progress);
      final closed = player.recovery.close();
      store.firstWrite.complete();
      store.read.complete(null);
      await connecting;
      expect(await closed, isTrue);
      expect(store.cursors.last.position, progress);
      expect(store.orders.last!.entries.single.track.id, songs.first.id);
    },
  );

  test('late reads lose to a newer selection and a blocked write coalesces progress', () async {
    final saved = _Player();
    await saved.open(directory.path);
    final songs = (await saved.gateway!.snapshot()).tracks
        .map(libraryPlaybackTrack)
        .toList();
    await saved.session.playTrack(songs.first);
    final slow = _SlowStore();
    final player = _Player();
    final connecting = player.recovery.connect(slow);
    await player.session.playTrack(songs.last);
    slow.read.complete(saved.session.checkpoint());
    await connecting;
    await slow.started.future;
    expect(player.playback.snapshot.track!.title, 'D');
    await player.playback.seek(const Duration(seconds: 4));
    await player.playback.seek(progress);
    final closing = player.close();
    expect(slow.cursors, hasLength(1));
    slow.firstWrite.complete();
    await closing;
    expect(slow.cursors.last.position, progress);
    expect(slow.orders, hasLength(2));
    expect(slow.orders.last, isNull);
  });
}
