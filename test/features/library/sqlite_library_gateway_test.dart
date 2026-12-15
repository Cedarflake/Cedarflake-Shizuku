import 'dart:io';
import 'dart:typed_data';

import 'package:cedarflake_shizuku/features/library/adapters/library_artwork_preview.dart';
import 'package:cedarflake_shizuku/features/library/adapters/library_schema.dart';
import 'package:cedarflake_shizuku/features/library/adapters/sqlite_library_gateway.dart';
import 'package:cedarflake_shizuku/features/library/application/library_gateway.dart';
import 'package:cedarflake_shizuku/features/library/domain/library_browse.dart';
import 'package:cedarflake_shizuku/features/library/domain/library_snapshot.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

void main() {
  late Directory scratch;
  late Directory music;
  late String catalog;
  setUp(() async {
    scratch = await Directory.systemTemp.createTemp('shizuku-library-test-');
    music = await Directory(p.join(scratch.path, 'music')).create();
    catalog = p.join(scratch.path, 'catalog');
  });
  tearDown(() async {
    await scratch.delete(recursive: true);
  });

  test(
    'catalog lease excludes another window and releases after close',
    () async {
      final first = await SqliteLibraryGateway.open(catalog);
      try {
        await expectLater(
          SqliteLibraryGateway.open(catalog),
          throwsA(LibraryFailure.inUse),
        );
        expect((await first.snapshot()).total, 0);
      } finally {
        await first.close();
      }
      final reopened = await SqliteLibraryGateway.open(catalog);
      await reopened.close();
    },
    skip: !Platform.isWindows,
  );

  test(
    'newer catalog is refused without mutation or a retained lease',
    () async {
      await Directory(catalog).create();
      final databasePath = p.join(catalog, 'library.sqlite');
      final newer = sqlite3.open(databasePath);
      newer.execute(
        'PRAGMA user_version=99; CREATE TABLE future_data(value TEXT);',
      );
      newer.execute("INSERT INTO future_data VALUES('retained')");
      newer.close();
      for (var attempt = 0; attempt < 2; attempt++) {
        await expectLater(
          SqliteLibraryGateway.open(catalog),
          throwsA(LibraryFailure.schema),
        );
      }
      final untouched = sqlite3.open(databasePath);
      try {
        expect(
          untouched.select('PRAGMA user_version').single.values.single,
          99,
        );
        expect(
          untouched.select('SELECT value FROM future_data').single['value'],
          'retained',
        );
      } finally {
        untouched.close();
      }
    },
  );

  test('old catalogs assign a reused offset path once and retain the owner on reopen', () async {
    await Directory(catalog).create();
    final db = sqlite3.open(p.join(catalog, 'library.sqlite'));
    final initial = p.join(music.path, 'FIRST.wav');
    final later = p.join(music.path, 'moved.wav');
    try {
      db.execute(librarySchema);
      db.execute('INSERT INTO sources(id,path,path_key) VALUES(1,?,?)', [
        music.path,
        music.path.toLowerCase(),
      ]);
      for (final (id, path, origin) in [
        (1, later, initial),
        (2, initial, null),
      ]) {
        db.execute(
          '''
          INSERT INTO tracks(id,source_id,path,path_key,title,size,modified,origin_path)
          VALUES(?,1,?,?,?,1,1,?)
        ''',
          [id, path, path.toLowerCase(), p.basename(path), origin],
        );
      }
    } finally {
      db.close();
    }

    Future<Map<int, String>> identities() async {
      final gateway = await SqliteLibraryGateway.open(catalog);
      try {
        final snapshots = await Future.wait([
          gateway.snapshot(),
          gateway.snapshot(),
        ]);
        final entries = snapshots.first.tracks;
        expect(snapshots.last.tracks, same(entries));
        final original = entries.singleWhere((t) => t.id == 1);
        final replacement = entries.singleWhere((t) => t.id == 2);
        expect(original.identity!.legacyKey, initial.toLowerCase());
        expect(replacement.identity!.legacyKey, isNull);
        expect(original.identity!.key, isNot(replacement.identity!.key));
        return {for (final t in entries) t.id: t.identity!.key};
      } finally {
        await gateway.close();
      }
    }

    final first = await identities();
    expect(await identities(), first);
  });

  test(
    'root, search and directory sort the same multilingual titles identically',
    () async {
      const titles = [
        'Ära.wav',
        'ärger.wav',
        'Été.wav',
        'αlpha.wav',
        'Ωmega.wav',
      ];
      for (final title in titles.reversed) {
        await File(p.join(music.path, title)).writeAsBytes(waveBytes());
      }
      final library = await SqliteLibraryGateway.open(catalog);
      try {
        await library.importFolder(music.path);
        final data = await finished(library);
        final folder = folderKey(data.sources.single.id, music.path);
        for (final descending in [false, true]) {
          final sort = (order: TrackOrder.title, descending: descending);
          for (final query in [
            LibraryQuery(LibrarySection.songs, sort),
            LibraryQuery(LibrarySection.songs, sort, search: 'wav'),
            LibraryQuery(LibrarySection.folders, sort, group: folder),
          ]) {
            expect(
              query.evaluate(data).songs.map((t) => t.title),
              descending ? titles.reversed : titles,
            );
          }
        }
      } finally {
        await library.close();
      }
    },
    skip: !Platform.isWindows,
  );

  test('Missing covers recover through rescan without re-reading known empty artwork', () async {
    final song = await File('test/fixtures/audio_metadata/tagged.flac')
        .copy(p.join(music.path, 'covered.flac'));
    final plain = File(p.join(music.path, 'plain.wav'));
    await plain.writeAsBytes(waveBytes());
    final original = await song.readAsBytes();
    final stat = await song.stat();
    final library = await SqliteLibraryGateway.open(catalog);
    final database = sqlite3.open(p.join(catalog, 'library.sqlite'));
    database.execute("INSERT INTO sources(id,path,path_key) VALUES(7,?,?)", [
      music.path,
      Platform.isWindows ? music.path.toLowerCase() : music.path,
    ]);
    database.execute(
      'INSERT INTO tracks(id,source_id,path,path_key,title,size,modified) VALUES(42,7,?,?,?,?,?)',
      [
        song.path,
        Platform.isWindows ? song.path.toLowerCase() : song.path,
        'Retained identity',
        stat.size,
        stat.modified.millisecondsSinceEpoch,
      ],
    );
    try {
      expect(
        database
            .select('SELECT artwork_revision FROM tracks')
            .single['artwork_revision'],
        0,
      );
      await library.importFolder(music.path);
      var snapshot = await finished(library);
      var covered = snapshot.tracks.singleWhere(
        (track) => track.path == song.path,
      );
      final noCover = snapshot.tracks.singleWhere(
        (track) => track.path == plain.path,
      );
      expect(covered.id, 42);
      expect(covered.artworkPath, isNotNull);
      expect(noCover.artworkPath, isNull);
      expect(snapshot.sources.single.hasIssues, isFalse);
      expect(
        database
            .select('SELECT artwork_revision FROM tracks')
            .map((row) => row['artwork_revision']),
        everyElement(libraryArtworkRevision),
      );
      database.execute('''
          CREATE TRIGGER reject_unchanged_no_cover BEFORE UPDATE ON tracks
          WHEN OLD.id=${noCover.id}
          BEGIN SELECT RAISE(ABORT, 'Unchanged audio was inspected again'); END;
        ''');
      for (final missingPath in [false, true]) {
        if (missingPath) {
          await File(covered.artworkPath!).delete();
        } else {
          database.execute(
            'UPDATE tracks SET artwork=NULL,artwork_revision=0 WHERE id=42',
          );
        }
        await library.importFolder(music.path);
        snapshot = await finished(library);
        covered = snapshot.tracks.singleWhere((track) => track.id == 42);
        expect(snapshot.sources.single.state, SourceScanState.complete);
        expect(snapshot.total, 2);
        expect(snapshot.sources.single.hasIssues, isFalse);
        expect(await File(covered.artworkPath!).exists(), isTrue);
        expect(
          await File(covered.artworkPath!).length(),
          lessThanOrEqualTo(libraryArtworkPreviewMaxBytes),
        );
      }
      expect(await song.readAsBytes(), original);
    } finally {
      database.close();
      await library.close();
    }
  });

  test(
    'real import preserves originals, IDs, issues and reopened catalog',
    () async {
      final song = File(p.join(music.path, '星の航路.wav'));
      final bytes = waveBytes();
      await song.writeAsBytes(bytes);
      await File(p.join(music.path, 'broken.mp3')).writeAsBytes([1, 2, 3]);
      await File(p.join(music.path, 'notes.txt')).writeAsString('not music');
      var library = await SqliteLibraryGateway.open(catalog);
      try {
        await library.importFolder(music.path);
        var snapshot = await finished(library);
        expect(snapshot.total, 1);
        expect(snapshot.sources.single.hasIssues, isTrue);
        expect(snapshot.tracks.single.title, '星の航路.wav');
        final id = snapshot.tracks.single.id;
        await library.importFolder(music.path);
        snapshot = await finished(library);
        expect(snapshot.total, 1);
        expect(snapshot.tracks.single.id, id);
        expect(await song.readAsBytes(), bytes);
        await library.close();
        library = await SqliteLibraryGateway.open(catalog);
        snapshot = await library.snapshot();
        expect(snapshot.tracks.single.id, id);
        expect(snapshot.sources.single.hasIssues, isTrue);
        final issues = (await library.scanIssues(snapshot.sources.single.id))
            .items;
        expect(issues.single.path, p.join(music.path, 'broken.mp3'));
        await expectLater(
          library.importFolder(scratch.path),
          throwsA(isA<LibraryFailure>()),
        );
        await music.rename(p.join(scratch.path, 'disconnected'));
        await library.importFolder(music.path);
        snapshot = await finished(library);
        expect(snapshot.sources.single.state, SourceScanState.unavailable);
        expect(snapshot.total, 1);
      } finally {
        await library.close();
      }
    },
  );

  test(
    'a corrupt artwork payload retains the playable catalog entry',
    () async {
      final bytes = await File('test/fixtures/audio_metadata/tagged.flac')
          .readAsBytes();
      final cover = await File('test/fixtures/audio_metadata/cover.png')
          .readAsBytes();
      var pictureOffset = -1;
      for (var index = 0; index <= bytes.length - cover.length; index++) {
        var matches = true;
        for (var offset = 0; offset < 8; offset++) {
          if (bytes[index + offset] != cover[offset]) {
            matches = false;
            break;
          }
        }
        if (matches) {
          pictureOffset = index;
          break;
        }
      }
      expect(pictureOffset, greaterThanOrEqualTo(0));
      bytes.fillRange(pictureOffset + 33, pictureOffset + cover.length, 0);
      final song = await File(p.join(music.path, 'broken-cover.flac'))
          .writeAsBytes(bytes);
      final library = await SqliteLibraryGateway.open(catalog);
      try {
        await library.importFolder(music.path);
        final snapshot = await finished(library);
        expect(snapshot.sources.single.state, SourceScanState.complete);
        expect(snapshot.tracks.single.title, '星の航路');
        expect(snapshot.tracks.single.artworkPath, isNull);
        final issues = (await library.scanIssues(snapshot.sources.single.id))
            .items;
        expect(issues.single.kind, ScanIssueKind.metadata);
        expect(await song.readAsBytes(), bytes);
      } finally {
        await library.close();
      }
    },
  );

  test(
    'resuming an import publishes the complete ordered collection',
    () async {
      final bytes = waveBytes();
      for (var index = 0; index < 201; index++) {
        await File(p.join(music.path, 'track-$index.wav')).writeAsBytes(bytes);
      }
      var library = await SqliteLibraryGateway.open(catalog);
      try {
        await library.importFolder(music.path);
        await library.stop();
        var snapshot = await library.snapshot();
        expect(snapshot.scanning, isFalse);
        await library.close();
        library = await SqliteLibraryGateway.open(catalog);
        await library.importFolder(music.path);
        snapshot = await finished(library);
        expect(snapshot.total, 201);
        expect(snapshot.tracks, hasLength(201));
        expect(
          snapshot.tracks.map((track) => track.id).toSet(),
          hasLength(201),
        );
        final titles = snapshot.tracks.map((track) => track.title).toList();
        expect(titles, [...titles]..sort());
        expect((await library.snapshot()).tracks, same(snapshot.tracks));
        expect(snapshot.sources.single.state, SourceScanState.complete);
      } finally {
        await library.close();
      }
    },
    timeout: const Timeout(Duration(seconds: 45)),
  );

  test('pending review inspects only flagged files once and keeps broken track IDs for retry', () async {
    final old = File(p.join(music.path, 'old.wav'));
    await old.writeAsBytes(waveBytes());
    final gateway = await SqliteLibraryGateway.open(catalog);
    await gateway.importFolder(music.path);
    final before = await finished(gateway);
    await gateway.close();
    final original = before.tracks.single;
    await old.writeAsBytes([1, 2, 3]);
    final missed = File(p.join(music.path, '录音.wav'));
    await missed.writeAsBytes(waveBytes());
    final broken = File(p.join(music.path, 'invalid.wav'));
    await broken.writeAsBytes([0, 1, 2, 3]);
    await File(p.join(music.path, 'unlisted.wav')).writeAsBytes(waveBytes());
    final db = sqlite3.open(p.join(catalog, 'library.sqlite'));
    try {
      for (final file in [
        old,
        missed,
        broken,
        File(p.join(music.path, 'offline.mp3')),
      ]) {
        db.execute(
          'INSERT INTO issues(source_id,path,path_key,code) VALUES(?,?,?,?)',
          [
            original.sourceId,
            file.path,
            Platform.isWindows ? file.path.toLowerCase() : file.path,
            'inspection',
          ],
        );
      }
    } finally {
      db.close();
    }
    final pending = sqlite3.open(p.join(catalog, 'library.sqlite'));
    pending.execute(
      "INSERT INTO issue_review SELECT source_id,path_key FROM issues WHERE code='inspection'",
    );
    pending.close();
    final library = await SqliteLibraryGateway.open(catalog);
    try {
      expect((await library.snapshot()).pendingReviews, 4);
      expect(await library.reviewIssues(), 1);
      final result = await library.snapshot();
      expect(result.pendingReviews, isZero);
      expect(result.total, 2);
      expect(
        result.tracks.singleWhere((t) => t.id == original.id).unplayable,
        isTrue,
      );
      expect(result.tracks.any((t) => t.path == missed.path), isTrue);
      expect(await library.reviewIssues(), isNull);
      await old.writeAsBytes(waveBytes());
      await library.retryTrack(original.id);
      final restored = (await library.snapshot()).tracks.singleWhere(
        (t) => t.id == original.id,
      );
      expect(restored.unplayable, isFalse);
      expect(
        (await library.scanIssues(original.sourceId!)).items
            .map((issue) => issue.path),
        unorderedEquals([broken.path, p.join(music.path, 'offline.mp3')]),
      );
    } finally {
      await library.close();
    }
  });

  test(
    'unplayable cleanup persists across rescans until the media changes',
    () async {
      final audio = waveBytes();
      final existing = await File(p.join(music.path, 'old.wav'))
          .writeAsBytes(audio);
      final healthy = await File(p.join(music.path, 'keep.wav'))
          .writeAsBytes(audio);
      var library = await SqliteLibraryGateway.open(catalog);
      try {
        await library.importFolder(music.path);
        final initial = await finished(library);
        final kept = initial.tracks.singleWhere((t) => t.path == healthy.path);
        await existing.writeAsBytes([1, 2, 3]);
        final rejected = await File(p.join(music.path, 'new.wav'))
            .writeAsBytes([4, 5, 6]);
        await library.importFolder(music.path);
        final damaged = await finished(library);
        final source = damaged.sources.single;
        expect(source.unplayableCount, 2);
        expect(
          damaged.tracks.singleWhere((t) => t.unplayable).path,
          existing.path,
        );
        expect(await library.cleanUnplayable(source, expectedCount: 2), 2);
        final cleaned = await library.snapshot();
        expect(cleaned.tracks.single.id, kept.id);
        expect(cleaned.sources.single.hasIssues, isFalse);
        expect(cleaned.sources.single.unplayableCount, isZero);
        expect((await library.scanIssues(source.id)).items, isEmpty);
        expect(await existing.readAsBytes(), [1, 2, 3]);
        expect(await rejected.readAsBytes(), [4, 5, 6]);

        await library.close();
        library = await SqliteLibraryGateway.open(catalog);
        await library.importFolder(music.path);
        final rescanned = await finished(library);
        expect(rescanned.tracks.single.id, kept.id);
        expect(rescanned.sources.single.hasIssues, isFalse);
        expect((await library.scanIssues(source.id)).items, isEmpty);

        await existing.writeAsBytes(audio);
        await rejected.writeAsBytes(audio);
        await library.importFolder(music.path);
        final restored = await finished(library);
        expect(
          restored.tracks.where((t) => t.playable).map((t) => t.path),
          unorderedEquals([existing.path, rejected.path, healthy.path]),
        );
        expect(restored.sources.single.hasIssues, isFalse);
      } finally {
        await library.close();
      }
    },
  );

  test(
    'unplayable cleanup protects missing, repaired and offline files',
    () async {
      final song = await File(p.join(music.path, 'song.wav'))
          .writeAsBytes(waveBytes());
      final missing = await File(p.join(music.path, 'missing.wav'))
          .writeAsBytes(waveBytes());
      final library = await SqliteLibraryGateway.open(catalog);
      try {
        await library.importFolder(music.path);
        final initial = await finished(library);
        final original = initial.tracks.singleWhere((t) => t.path == song.path);
        await song.writeAsBytes([1, 2, 3]);
        await missing.writeAsBytes([4, 5, 6]);
        await library.importFolder(music.path);
        expect((await finished(library)).sources.single.unplayableCount, 2);
        await missing.delete();
        await library.importFolder(music.path);
        final source = (await finished(library)).sources.single;
        expect(source.unplayableCount, 1);

        await song.writeAsBytes(waveBytes());
        expect(await library.cleanUnplayable(source, expectedCount: 1), isZero);
        await library.importFolder(music.path);
        final restored = await finished(library);
        expect(restored.tracks.singleWhere((t) => t.playable).id, original.id);
        expect(
          restored.tracks.singleWhere((t) => t.missing).path,
          missing.path,
        );

        await song.writeAsBytes([1, 2, 3]);
        await library.importFolder(music.path);
        final confirmed = (await finished(library)).sources.single;
        await music.rename(p.join(scratch.path, 'offline'));
        await expectLater(
          library.cleanUnplayable(confirmed, expectedCount: 1),
          throwsA(LibraryFailure.unavailable),
        );
        expect((await library.snapshot()).total, 2);
        expect(
          (await library.scanIssues(confirmed.id)).items.map((i) => i.path),
          contains(song.path),
        );
      } finally {
        await library.close();
      }
    },
  );

  test(
    'single issue retry admits repaired files and restores existing track IDs',
    () async {
      final existing = await File(p.join(music.path, 'old.wav'))
          .writeAsBytes(waveBytes());
      final library = await SqliteLibraryGateway.open(catalog);
      try {
        await library.importFolder(music.path);
        final original = (await finished(library)).tracks.single;
        await existing.writeAsBytes([1, 2, 3]);
        final missed = await File(p.join(music.path, 'missed.wav'))
            .writeAsBytes([1, 2, 3]);
        await library.importFolder(music.path);
        final damaged = await finished(library);
        final source = damaged.sources.single;
        expect(damaged.tracks.single.unplayable, isTrue);
        expect(await library.retryScanIssues(source, path: missed.path), 1);
        await missed.writeAsBytes(waveBytes());
        await existing.writeAsBytes(waveBytes());
        expect(
          await library.retryScanIssues(source, path: missed.path),
          isZero,
        );
        final recovered = await library.snapshot();
        expect(recovered.total, 2);
        expect(
          recovered.tracks.singleWhere((t) => t.id == original.id).unplayable,
          isTrue,
        );
        expect(
          (await library.scanIssues(source.id)).items.single.path,
          existing.path,
        );
        expect(
          await library.retryScanIssues(source, path: existing.path),
          isZero,
        );
        final restored = await library.snapshot();
        expect(
          restored.tracks.singleWhere((t) => t.id == original.id).playable,
          isTrue,
        );
        expect(restored.sources.single.hasIssues, isFalse);
        final unrelated = await File(p.join(music.path, 'unlisted.wav'))
            .writeAsBytes(waveBytes());
        expect(
          await library.retryScanIssues(source, path: unrelated.path),
          isZero,
        );
        expect((await library.snapshot()).total, 2);
        await music.rename(p.join(scratch.path, 'offline'));
        await expectLater(
          library.retryScanIssues(source),
          throwsA(LibraryFailure.unavailable),
        );
      } finally {
        await library.close();
      }
    },
  );

  test(
    'issue batches share a source count and retry covers unvisited paths',
    () async {
      final other = await Directory(p.join(scratch.path, 'other')).create();
      final otherSong = await File(p.join(other.path, 'other.wav'))
          .writeAsBytes([1, 2, 3]);
      final library = await SqliteLibraryGateway.open(catalog);
      final db = sqlite3.open(p.join(catalog, 'library.sqlite'));
      try {
        await library.importFolder(music.path);
        final source = (await finished(library)).sources.single;
        await library.importFolder(other.path);
        final second = (await finished(library)).sources.last;
        await otherSong.writeAsBytes(waveBytes());
        final folder = await Directory(p.join(music.path, 'z-folder')).create();
        final nested = await File(p.join(folder.path, '子项.wav'))
            .writeAsBytes(waveBytes());
        await File(p.join(music.path, 'unlisted.wav'))
            .writeAsBytes(waveBytes());
        db.execute("INSERT INTO work VALUES(?,?,'directory')", [
          source.id,
          music.path,
        ]);
        for (final path in [
          for (var i = 0; i < ScanIssuePage.size; i++)
            p.join(music.path, '$i.wav'),
          folder.path,
        ]) {
          db.execute(
            "INSERT INTO issues(source_id,path,path_key,code) VALUES(?,?,?,'inspection')",
            [source.id, path, Platform.isWindows ? path.toLowerCase() : path],
          );
        }
        db.execute(
          "INSERT INTO issues(source_id,path,path_key,code) VALUES(?,?,?,'dismissed')",
          [source.id, 'ignored.wav', 'ignored.wav'],
        );
        final first = await library.scanIssues(source.id);
        expect(first.total, ScanIssuePage.size + 1);
        expect(first.items, hasLength(ScanIssuePage.size));
        expect(first.items.map((i) => i.path), isNot(contains(folder.path)));
        final last = await library.scanIssues(source.id, page: 1);
        expect(last.total, first.total);
        expect(last.items.single.path, folder.path);
        expect(await library.retryScanIssues(source), ScanIssuePage.size);
        final after = await library.scanIssues(source.id, page: 1);
        expect(after.total, ScanIssuePage.size);
        expect(after.number, 0);
        expect(after.items, hasLength(ScanIssuePage.size));
        expect((await library.snapshot()).tracks.single.path, nested.path);
        expect(
          (await library.scanIssues(second.id)).items.single.path,
          otherSong.path,
        );
        expect(db.select('SELECT path FROM work').single['path'], music.path);
      } finally {
        db.close();
        await library.close();
      }
    },
  );

  test(
    'stop and close cancel only the issue retry and retain unfinished work',
    () async {
      final library = await SqliteLibraryGateway.open(catalog);
      try {
        await library.importFolder(music.path);
        final source = (await finished(library)).sources.single;
        final db = sqlite3.open(p.join(catalog, 'library.sqlite'));
        try {
          for (var i = 0; i < 128; i++) {
            final path = p.join(music.path, '$i.wav');
            db.execute(
              "INSERT INTO issues(source_id,path,path_key,code) VALUES(?,?,?,'inspection')",
              [source.id, path, Platform.isWindows ? path.toLowerCase() : path],
            );
          }
        } finally {
          db.close();
        }
        for (final cancel in [library.stop, library.close]) {
          final retry = expectLater(
            library.retryScanIssues(source),
            throwsA(LibraryFailure.stopped),
          );
          await cancel();
          await retry;
        }
        final reopened = await SqliteLibraryGateway.open(catalog);
        try {
          expect(await reopened.retryScanIssues(source), 128);
        } finally {
          await reopened.close();
        }
      } finally {
        await library.close();
      }
    },
  );

  test('a damaged MP3 tag does not exclude otherwise playable audio', () async {
    final bytes = await File('test/fixtures/audio_metadata/tagged.mp3')
        .readAsBytes();
    final headerSize = bytes
        .skip(6)
        .take(4)
        .fold<int>(0, (n, b) => n * 128 + b);
    final tag = Uint8List(128)
      ..setAll(0, 'TAG'.codeUnits)
      ..setAll(3, [206, 247, 202, 169, 211, 189])
      ..setAll(33, [205, 245, 206, 172]);
    final mp3 = File(p.join(music.path, '007西施咏.mp3'));
    await mp3.writeAsBytes([...bytes.skip(10 + headerSize), ...tag]);
    final library = await SqliteLibraryGateway.open(catalog);
    try {
      await library.importFolder(music.path);
      final track = (await finished(library)).tracks.single;
      expect(track.title, '西施咏');
      expect(track.artist, '王维');
      expect(track.durationMs, greaterThan(0));
    } finally {
      await library.close();
    }
  }, skip: !Platform.isWindows);

  test('close during scan retains a resumable catalog', () async {
    for (var index = 0; index < 80; index++) {
      await File(p.join(music.path, '$index.wav')).writeAsBytes(waveBytes());
    }
    var library = await SqliteLibraryGateway.open(catalog);
    await library.importFolder(music.path);
    await library.close();
    library = await SqliteLibraryGateway.open(catalog);
    try {
      await library.importFolder(music.path);
      expect((await finished(library)).total, 80);
    } finally {
      await library.close();
    }
  });

  for (final useCaseVariant in [false, true]) {
    test(
      useCaseVariant
          ? 'Unicode Windows path casing retains identity when retrying artwork'
          : 'artwork write failure retains track metadata and reports an issue',
      () async {
        final root = useCaseVariant
            ? await Directory(p.join(music.path, 'ÄLBUM')).create()
            : music;
        final song = await File('test/fixtures/audio_metadata/tagged.flac')
            .copy(p.join(root.path, '星の航路.flac'));
        final stat = await song.stat();
        final library = await SqliteLibraryGateway.open(catalog);
        try {
          final occupied = Directory(
            p.join(
              catalog,
              'artwork',
              '1-${stat.modified.millisecondsSinceEpoch}-${stat.size}.cover.tmp',
            ),
          );
          await occupied.create();
          await library.importFolder(root.path);
          final snapshot = await finished(library);
          expect(snapshot.total, 1);
          expect(snapshot.tracks.single.title, '星の航路');
          expect(snapshot.tracks.single.artworkPath, isNull);
          final issues = (await library.scanIssues(snapshot.sources.single.id))
              .items;
          expect(issues.single.kind, ScanIssueKind.metadata);
          expect(issues.single.path, song.path);
          expect(await occupied.exists(), isTrue);
          final trackId = snapshot.tracks.single.id;
          await occupied.delete();
          await library.importFolder(
            useCaseVariant ? root.path.toLowerCase() : root.path,
          );
          final recovered = await finished(library);
          expect(recovered.sources, hasLength(1));
          expect(recovered.total, 1);
          expect(recovered.tracks.single.id, trackId);
          expect(recovered.tracks.single.artworkPath, isNotNull);
          expect(recovered.sources.single.hasIssues, isFalse);
          expect(
            (await library.scanIssues(recovered.sources.single.id)).items,
            isEmpty,
          );
        } finally {
          await library.close();
        }
      },
      skip: useCaseVariant && !Platform.isWindows,
    );
  }

  test(
    'source removal is atomic and preserves media and other sources',
    () async {
      final bytes = waveBytes();
      final sourceFile = await File(p.join(music.path, 'retained.wav'))
          .writeAsBytes(bytes);
      final other = await Directory(p.join(scratch.path, 'other')).create();
      await File(p.join(other.path, 'other.wav')).writeAsBytes(bytes);
      final library = await SqliteLibraryGateway.open(catalog);
      final database = sqlite3.open(p.join(catalog, 'library.sqlite'));
      try {
        await library.importFolder(music.path);
        final sourceId = (await finished(library)).sources.single.id;
        await library.importFolder(other.path);
        await finished(library);
        database.execute('INSERT INTO work VALUES(?,?,?)', [
          sourceId,
          music.path,
          'directory',
        ]);
        database.execute(
          'INSERT INTO issues(source_id,path,path_key,code) VALUES(?,?,?,?)',
          [sourceId, sourceFile.path, sourceFile.path, 'inspection'],
        );
        database.execute('''
        CREATE TRIGGER reject_source_removal BEFORE DELETE ON sources
        BEGIN SELECT RAISE(ABORT, 'Injected removal failure'); END;
      ''');
        await expectLater(
          library.removeSource(sourceId),
          throwsA(isA<LibraryFailure>()),
        );
        final retained = await library.snapshot();
        expect(retained.total, 2);
        expect(retained.sources, hasLength(2));
        expect(retained.sources.singleWhere((s) => s.hasIssues).id, sourceId);
        expect(
          (await library.scanIssues(sourceId)).items.single.path,
          sourceFile.path,
        );
        expect(
          (await library.scanIssues(retained.sources.last.id)).items,
          isEmpty,
        );
        expect(database.select('SELECT * FROM work'), hasLength(1));
        database.execute('DROP TRIGGER reject_source_removal');
        await library.removeSource(sourceId);
        final removed = await library.snapshot();
        expect(removed.sources.single.path, other.path);
        expect(removed.total, 1);
        expect(removed.tracks.single.path, p.join(other.path, 'other.wav'));
        expect(removed.sources.single.hasIssues, isFalse);
        expect((await library.scanIssues(sourceId)).items, isEmpty);
        expect(database.select('SELECT * FROM work'), isEmpty);
        expect(database.select('PRAGMA foreign_key_check'), isEmpty);
        expect(await sourceFile.readAsBytes(), bytes);
        await library.importFolder(music.path);
        expect((await finished(library)).total, 2);
      } finally {
        database.close();
        await library.close();
      }
    },
  );

  test('database failure retains pending work until recovery', () async {
    final album = await Directory(p.join(music.path, 'album')).create();
    await File(p.join(album.path, 'song.wav')).writeAsBytes(waveBytes());
    final library = await SqliteLibraryGateway.open(catalog);
    final database = sqlite3.open(p.join(catalog, 'library.sqlite'));
    try {
      database.execute('''
        CREATE TRIGGER reject_file_work BEFORE INSERT ON work
        WHEN NEW.kind='file'
        BEGIN SELECT RAISE(ABORT, 'Injected write failure'); END;
      ''');
      await library.importFolder(music.path);
      final failed = await finished(library);
      expect(failed.sources.single.state, SourceScanState.failed);
      expect(failed.total, 0);
      expect(failed.sources.single.hasIssues, isFalse);
      expect(
        database.select('SELECT path FROM work').single['path'],
        album.path,
      );
      database.execute('DROP TRIGGER reject_file_work');
      await library.importFolder(music.path);
      final recovered = await finished(library);
      expect(recovered.sources.single.state, SourceScanState.complete);
      expect(recovered.total, 1);
      expect(database.select('SELECT * FROM work'), isEmpty);
    } finally {
      database.close();
      await library.close();
    }
  });
}

Future<LibrarySnapshot> finished(SqliteLibraryGateway gateway) async {
  final deadline = DateTime.now().add(const Duration(seconds: 25));
  while (true) {
    final snapshot = await gateway.snapshot();
    if (!snapshot.scanning) return snapshot;
    if (DateTime.now().isAfter(deadline)) {
      throw StateError('Scan did not finish');
    }
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

Uint8List waveBytes() {
  final bytes = Uint8List(44 + 160);
  final data = ByteData.sublistView(bytes);
  void text(int offset, String text) {
    bytes.setRange(offset, offset + text.length, text.codeUnits);
  }

  text(0, 'RIFF');
  data.setUint32(4, bytes.length - 8, Endian.little);
  text(8, 'WAVE');
  text(12, 'fmt ');
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little);
  data.setUint16(22, 1, Endian.little);
  data.setUint32(24, 8000, Endian.little);
  data.setUint32(28, 16000, Endian.little);
  data.setUint16(32, 2, Endian.little);
  data.setUint16(34, 16, Endian.little);
  text(36, 'data');
  data.setUint32(40, 160, Endian.little);
  return bytes;
}
