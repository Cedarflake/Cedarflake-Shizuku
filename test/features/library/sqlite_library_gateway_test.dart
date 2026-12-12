import 'dart:io';
import 'dart:typed_data';

import 'package:cedarflake_shizuku/features/library/adapters/library_artwork_preview.dart';
import 'package:cedarflake_shizuku/features/library/adapters/sqlite_library_gateway.dart';
import 'package:cedarflake_shizuku/features/library/application/library_gateway.dart';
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
          throwsA(
            isA<LibraryFailure>().having(
              (error) => error.code,
              'code',
              'inUse',
            ),
          ),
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
        'PRAGMA user_version=5; CREATE TABLE future_data(value TEXT);',
      );
      newer.execute("INSERT INTO future_data VALUES('retained')");
      newer.close();
      for (var attempt = 0; attempt < 2; attempt++) {
        await expectLater(
          SqliteLibraryGateway.open(catalog),
          throwsA(
            isA<LibraryFailure>().having(
              (error) => error.code,
              'code',
              'schema',
            ),
          ),
        );
      }
      final untouched = sqlite3.open(databasePath);
      try {
        expect(untouched.select('PRAGMA user_version').single.values.single, 5);
        expect(
          untouched.select('SELECT value FROM future_data').single['value'],
          'retained',
        );
      } finally {
        untouched.close();
      }
    },
  );

  test(
    'version one migration preserves catalog and merges issue identities',
    () async {
      final legacy = await versionOneCatalog(catalog, music.path);
      final upperPath = p.join(music.path, 'ÄLBUM.FLAC');
      final lowerPath = p.join(music.path, 'älbum.flac');
      final artworkPath = p.join(catalog, 'artwork', 'retained.cover');
      try {
        legacy.execute(
          '''INSERT INTO tracks(id,source_id,path,path_key,title,artwork,size,modified)
           VALUES(42,7,?,?,?,?,123,456)''',
          [
            upperPath,
            Platform.isWindows ? upperPath.toLowerCase() : upperPath,
            '元の曲名',
            artworkPath,
          ],
        );
        legacy.execute('INSERT INTO work VALUES(7,?,?)', [
          music.path,
          'directory',
        ]);
        legacy.execute('INSERT INTO issues VALUES(7,?,?)', [
          upperPath,
          'inspection',
        ]);
        for (var index = 0; index < 250; index++) {
          legacy.execute('INSERT INTO issues VALUES(7,?,?)', [
            p.join(music.path, 'track-$index.mp3'),
            'inspection',
          ]);
        }
        legacy.execute('INSERT INTO issues VALUES(7,?,?)', [
          lowerPath,
          'metadata',
        ]);
      } finally {
        legacy.close();
      }

      for (var attempt = 0; attempt < 2; attempt++) {
        final library = await SqliteLibraryGateway.open(catalog);
        try {
          final snapshot = await library.snapshot();
          expect(snapshot.total, 1);
          expect(snapshot.tracks.single.id, 42);
          expect(snapshot.tracks.single.title, '元の曲名');
          expect(snapshot.tracks.single.path, upperPath);
          expect(snapshot.tracks.single.artworkPath, artworkPath);
          expect(snapshot.sources.single.id, 7);
          expect(snapshot.sources.single.visited, 9);
          expect(snapshot.sources.single.state, SourceScanState.interrupted);
          expect(snapshot.sources.single.hasIssues, isTrue);
          expect(await library.scanIssues(7), hasLength(100));
        } finally {
          await library.close();
        }
      }
      final migrated = sqlite3.open(p.join(catalog, 'library.sqlite'));
      try {
        expect(migrated.select('PRAGMA user_version').single.values.single, 4);
        expect(
          migrated
              .select('SELECT artwork_revision FROM tracks')
              .single['artwork_revision'],
          0,
        );
        expect(
          migrated.select('SELECT COUNT(*) AS n FROM issues').single['n'],
          Platform.isWindows ? 251 : 252,
        );
        final identity = Platform.isWindows
            ? lowerPath.toLowerCase()
            : lowerPath;
        final retained = migrated.select(
          'SELECT path,code FROM issues WHERE source_id=7 AND path_key=?',
          [identity],
        );
        expect(retained.single, {'path': lowerPath, 'code': 'metadata'});
        expect(migrated.select('SELECT source_id,path,kind FROM work').single, {
          'source_id': 7,
          'path': music.path,
          'kind': 'directory',
        });
        expect(migrated.select('PRAGMA foreign_key_check'), isEmpty);
      } finally {
        migrated.close();
      }
    },
  );

  test(
    'failed migration rolls back and releases the catalog for retry',
    () async {
      final legacy = await versionOneCatalog(catalog, music.path);
      final validPath = p.join(music.path, 'valid.mp3');
      final invalidPath = p.join(music.path, 'invalid.mp3');
      try {
        legacy.execute('INSERT INTO issues VALUES(7,?,?)', [
          validPath,
          'inspection',
        ]);
        legacy.execute('INSERT INTO issues VALUES(99,?,?)', [
          invalidPath,
          'metadata',
        ]);
      } finally {
        legacy.close();
      }
      await expectLater(
        SqliteLibraryGateway.open(catalog),
        throwsA(
          isA<LibraryFailure>().having(
            (error) => error.code,
            'code',
            'storage',
          ),
        ),
      );

      final unchanged = sqlite3.open(p.join(catalog, 'library.sqlite'));
      try {
        expect(unchanged.select('PRAGMA user_version').single.values.single, 1);
        expect(unchanged.select('SELECT * FROM issues'), hasLength(2));
        expect(
          unchanged.select('SELECT state FROM sources').single['state'],
          'scanning',
        );
        expect(
          unchanged.select(
            "SELECT name FROM sqlite_master WHERE name='issues_v2'",
          ),
          isEmpty,
        );
        unchanged.execute('DELETE FROM issues WHERE source_id=99');
      } finally {
        unchanged.close();
      }
      final recovered = await SqliteLibraryGateway.open(catalog);
      try {
        final snapshot = await recovered.snapshot();
        expect(snapshot.sources.single.state, SourceScanState.interrupted);
        expect((await recovered.scanIssues(7)).single.path, validPath);
      } finally {
        await recovered.close();
      }
    },
  );

  test('version two covers recover through rescan without re-reading known empty artwork', () async {
    final song = await File('test/fixtures/audio_metadata/tagged.flac')
        .copy(p.join(music.path, 'covered.flac'));
    final plain = File(p.join(music.path, 'plain.wav'));
    await plain.writeAsBytes(waveBytes());
    final original = await song.readAsBytes();
    final stat = await song.stat();
    final legacy = await versionOneCatalog(catalog, music.path);
    legacy.execute('''
        DROP TABLE issues;
        CREATE TABLE issues(source_id INTEGER NOT NULL REFERENCES sources(id), path TEXT NOT NULL, path_key TEXT NOT NULL, code TEXT NOT NULL, PRIMARY KEY(source_id,path_key));
        PRAGMA user_version=2;
      ''');
    legacy.execute(
      'INSERT INTO tracks(id,source_id,path,path_key,title,size,modified) VALUES(42,7,?,?,?,?,?)',
      [
        song.path,
        Platform.isWindows ? song.path.toLowerCase() : song.path,
        'Retained identity',
        stat.size,
        stat.modified.millisecondsSinceEpoch,
      ],
    );
    legacy.close();
    final library = await SqliteLibraryGateway.open(catalog);
    final database = sqlite3.open(p.join(catalog, 'library.sqlite'));
    try {
      expect(database.select('PRAGMA user_version').single.values.single, 4);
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
        final issues = await library.scanIssues(snapshot.sources.single.id);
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
        final issues = await library.scanIssues(snapshot.sources.single.id);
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

  test('upgrade reviews only flagged files once and keeps broken track IDs for retry', () async {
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
      db.execute(
        'DROP TABLE issue_review; ALTER TABLE tracks DROP COLUMN duration_measured; PRAGMA user_version=3',
      );
      for (final file in [
        old,
        missed,
        broken,
        File(p.join(music.path, 'offline.mp3')),
      ]) {
        db.execute('INSERT INTO issues VALUES(?,?,?,?)', [
          original.sourceId,
          file.path,
          Platform.isWindows ? file.path.toLowerCase() : file.path,
          'inspection',
        ]);
      }
    } finally {
      db.close();
    }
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
        (await library.scanIssues(original.sourceId))
            .map((issue) => issue.path),
        unorderedEquals([broken.path, p.join(music.path, 'offline.mp3')]),
      );
    } finally {
      await library.close();
    }
  });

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
          final issues = await library.scanIssues(snapshot.sources.single.id);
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
            await library.scanIssues(recovered.sources.single.id),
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
        database.execute('INSERT INTO issues VALUES(?,?,?,?)', [
          sourceId,
          sourceFile.path,
          sourceFile.path,
          'inspection',
        ]);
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
          (await library.scanIssues(sourceId)).single.path,
          sourceFile.path,
        );
        expect(await library.scanIssues(retained.sources.last.id), isEmpty);
        expect(database.select('SELECT * FROM work'), hasLength(1));
        database.execute('DROP TRIGGER reject_source_removal');
        await library.removeSource(sourceId);
        final removed = await library.snapshot();
        expect(removed.sources.single.path, other.path);
        expect(removed.total, 1);
        expect(removed.tracks.single.path, p.join(other.path, 'other.wav'));
        expect(removed.sources.single.hasIssues, isFalse);
        expect(await library.scanIssues(sourceId), isEmpty);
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

Future<Database> versionOneCatalog(String catalog, String sourcePath) async {
  await Directory(catalog).create();
  final database = sqlite3.open(p.join(catalog, 'library.sqlite'));
  try {
    database.execute('''
      PRAGMA foreign_keys=OFF;
      CREATE TABLE sources(id INTEGER PRIMARY KEY, path TEXT NOT NULL, path_key TEXT NOT NULL UNIQUE, state TEXT NOT NULL DEFAULT 'interrupted', visited INTEGER NOT NULL DEFAULT 0);
      CREATE TABLE tracks(id INTEGER PRIMARY KEY, source_id INTEGER NOT NULL REFERENCES sources(id), path TEXT NOT NULL, path_key TEXT NOT NULL UNIQUE, title TEXT NOT NULL, artist TEXT, album TEXT, genre TEXT, duration_ms INTEGER, artwork TEXT, size INTEGER NOT NULL, modified INTEGER NOT NULL);
      CREATE TABLE work(source_id INTEGER NOT NULL REFERENCES sources(id), path TEXT NOT NULL, kind TEXT NOT NULL, PRIMARY KEY(source_id,path));
      CREATE TABLE issues(source_id INTEGER NOT NULL REFERENCES sources(id), path TEXT NOT NULL, code TEXT NOT NULL, PRIMARY KEY(source_id,path));
      PRAGMA user_version=1;
    ''');
    database.execute('INSERT INTO sources VALUES(7,?,?,?,9)', [
      sourcePath,
      Platform.isWindows
          ? p.normalize(sourcePath).toLowerCase()
          : p.normalize(sourcePath),
      'scanning',
    ]);
    return database;
  } catch (_) {
    database.close();
    rethrow;
  }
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
