import 'dart:io';
import 'dart:typed_data';

import 'package:cedarflake_shizuku/features/library/adapters/catalog/library_schema.dart';
import 'package:cedarflake_shizuku/features/library/adapters/catalog/sqlite_library_gateway.dart';
import 'package:cedarflake_shizuku/features/library/application/library_failure.dart';
import 'package:cedarflake_shizuku/features/library/domain/library_browse.dart';
import 'package:cedarflake_shizuku/features/library/domain/library_snapshot.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../support/catalog_fixture.dart';
import '../../../support/silent_wav.dart';

void main() {
  late CatalogFixture files;
  setUp(() async {
    files = await CatalogFixture.create();
  });

  test(
    'catalog lease excludes another window and releases after close',
    () async {
      final first = await SqliteLibraryGateway.open(files.catalog);
      try {
        await expectLater(
          SqliteLibraryGateway.open(files.catalog),
          throwsA(LibraryFailure.inUse),
        );
        expect((await first.snapshot()).total, 0);
      } finally {
        await first.close();
      }
      final reopened = await SqliteLibraryGateway.open(files.catalog);
      await reopened.close();
    },
    skip: !Platform.isWindows,
  );

  test(
    'newer catalog is refused without mutation or a retained lease',
    () async {
      await Directory(files.catalog).create();
      final databasePath = p.join(files.catalog, 'library.sqlite');
      final newer = sqlite3.open(databasePath);
      newer.execute(
        'PRAGMA user_version=99; CREATE TABLE future_data(value TEXT);',
      );
      newer.execute("INSERT INTO future_data VALUES('retained')");
      newer.close();
      for (var attempt = 0; attempt < 2; attempt++) {
        await expectLater(
          SqliteLibraryGateway.open(files.catalog),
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

  test('upgrade preserves an older cursor without guessing a list from its label', () async {
    final path = p.join(files.music.path, 'track.wav');
    await File(path).writeAsBytes(shortWav());
    final original = await SqliteLibraryGateway.open(files.catalog);
    try {
      await files.scan(original);
    } finally {
      await original.close();
    }
    final db = sqlite3.open(files.database);
    try {
      db.execute('ALTER TABLE playback_cursor DROP COLUMN source_key');
      db.execute(
        'INSERT INTO playback_entries SELECT 0, 5, token, 0 FROM song_identity',
      );
      db.execute(
        """
        INSERT INTO playback_cursor
          (singleton,active_id,active_path,elapsed_us,duration_us,next_slot,shuffled,repeat_mode,history,priority,origin)
        VALUES(1,5,?,7500000,160000000,1,1,'off','[]','[]','Mix')
      """,
        [path],
      );
    } finally {
      db.close();
    }
    for (var pass = 0; pass < 2; pass++) {
      final gateway = await SqliteLibraryGateway.open(files.catalog);
      try {
        final saved = (await gateway.readPlayback())!;
        expect(saved.cursor.active?.track.path, path);
        expect(saved.cursor.origin, 'Mix');
        expect(saved.cursor.source, isNull);
        expect(saved.cursor.position, const Duration(milliseconds: 7500));
        expect(saved.cursor.shuffle, isTrue);
      } finally {
        await gateway.close();
      }
    }
  });

  test('old catalogs assign a reused offset path once and retain the owner on reopen', () async {
    await Directory(files.catalog).create();
    final db = sqlite3.open(p.join(files.catalog, 'library.sqlite'));
    final initial = p.join(files.music.path, 'FIRST.wav');
    final later = p.join(files.music.path, 'moved.wav');
    try {
      db.execute(librarySchema);
      db.execute('INSERT INTO sources(id,path,path_key) VALUES(1,?,?)', [
        files.music.path,
        files.music.path.toLowerCase(),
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
      final gateway = await SqliteLibraryGateway.open(files.catalog);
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
        await File(p.join(files.music.path, title)).writeAsBytes(shortWav());
      }
      final library = await SqliteLibraryGateway.open(files.catalog);
      try {
        await library.importFolder(files.music.path);
        final data = await waitForScan(library);
        final folder = folderKey(data.sources.single.id, files.music.path);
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

  test(
    'real import preserves originals, IDs, issues and reopened catalog',
    () async {
      final song = File(p.join(files.music.path, '星の航路.wav'));
      final bytes = shortWav();
      await song.writeAsBytes(bytes);
      await File(p.join(files.music.path, 'broken.mp3'))
          .writeAsBytes([1, 2, 3]);
      await File(p.join(files.music.path, 'notes.txt'))
          .writeAsString('not files.music');
      var library = await SqliteLibraryGateway.open(files.catalog);
      try {
        await library.importFolder(files.music.path);
        var snapshot = await waitForScan(library);
        expect(snapshot.total, 1);
        expect(snapshot.sources.single.hasIssues, isTrue);
        expect(snapshot.tracks.single.title, '星の航路.wav');
        final id = snapshot.tracks.single.id;
        await library.importFolder(files.music.path);
        snapshot = await waitForScan(library);
        expect(snapshot.total, 1);
        expect(snapshot.tracks.single.id, id);
        expect(await song.readAsBytes(), bytes);
        await library.close();
        library = await SqliteLibraryGateway.open(files.catalog);
        snapshot = await library.snapshot();
        expect(snapshot.tracks.single.id, id);
        expect(snapshot.sources.single.hasIssues, isTrue);
        final issues = (await library.scanIssues(snapshot.sources.single.id))
            .items;
        expect(issues.single.path, p.join(files.music.path, 'broken.mp3'));
        await expectLater(
          library.importFolder(files.scratch.path),
          throwsA(isA<LibraryFailure>()),
        );
        await files.music.rename(p.join(files.scratch.path, 'disconnected'));
        await library.importFolder(files.music.path);
        snapshot = await waitForScan(library);
        expect(snapshot.sources.single.state, SourceScanState.unavailable);
        expect(snapshot.total, 1);
      } finally {
        await library.close();
      }
    },
  );

  test(
    'resuming an import publishes the complete ordered collection',
    () async {
      final bytes = shortWav();
      for (var index = 0; index < 201; index++) {
        await File(p.join(files.music.path, 'track-$index.wav'))
            .writeAsBytes(bytes);
      }
      var library = await SqliteLibraryGateway.open(files.catalog);
      try {
        await library.importFolder(files.music.path);
        await library.stop();
        var snapshot = await library.snapshot();
        expect(snapshot.scanning, isFalse);
        await library.close();
        library = await SqliteLibraryGateway.open(files.catalog);
        await library.importFolder(files.music.path);
        await library.stopPlaylistImport();
        snapshot = await waitForScan(library);
        expect(snapshot.sources.single.state, SourceScanState.complete);
        expect(snapshot.total, 201);
        expect(snapshot.tracks, hasLength(201));
        expect(
          snapshot.tracks.map((track) => track.id).toSet(),
          hasLength(201),
        );
        final titles = snapshot.tracks.map((track) => track.title).toList();
        expect(titles, [...titles]..sort());
        await library.importFolder(files.music.path);
        final unchanged = await waitForScan(library);
        expect(unchanged.sources.single.state, SourceScanState.complete);
        expect(unchanged.tracks, same(snapshot.tracks));
      } finally {
        await library.close();
      }
    },
    timeout: const Timeout(Duration(seconds: 45)),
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
    final mp3 = File(p.join(files.music.path, '007西施咏.mp3'));
    await mp3.writeAsBytes([...bytes.skip(10 + headerSize), ...tag]);
    final library = await SqliteLibraryGateway.open(files.catalog);
    try {
      await library.importFolder(files.music.path);
      final track = (await waitForScan(library)).tracks.single;
      expect(track.title, '西施咏');
      expect(track.artist, '王维');
      expect(track.durationMs, greaterThan(0));
    } finally {
      await library.close();
    }
  }, skip: !Platform.isWindows);

  test('close during scan retains a resumable catalog', () async {
    for (var index = 0; index < 80; index++) {
      await File(p.join(files.music.path, '$index.wav'))
          .writeAsBytes(shortWav());
    }
    var library = await SqliteLibraryGateway.open(files.catalog);
    await library.importFolder(files.music.path);
    await library.close();
    library = await SqliteLibraryGateway.open(files.catalog);
    try {
      await library.importFolder(files.music.path);
      expect((await waitForScan(library)).total, 80);
    } finally {
      await library.close();
    }
  });

  test(
    'source removal is atomic and preserves media and other sources',
    () async {
      final bytes = shortWav();
      final sourceFile = await File(p.join(files.music.path, 'retained.wav'))
          .writeAsBytes(bytes);
      final other = await Directory(p.join(files.scratch.path, 'other'))
          .create();
      await File(p.join(other.path, 'other.wav')).writeAsBytes(bytes);
      final library = await SqliteLibraryGateway.open(files.catalog);
      final database = sqlite3.open(p.join(files.catalog, 'library.sqlite'));
      try {
        await library.importFolder(files.music.path);
        final sourceId = (await waitForScan(library)).sources.single.id;
        await library.importFolder(other.path);
        await waitForScan(library);
        database.execute('INSERT INTO work VALUES(?,?,?)', [
          sourceId,
          files.music.path,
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
        await library.importFolder(files.music.path);
        expect((await waitForScan(library)).total, 2);
      } finally {
        database.close();
        await library.close();
      }
    },
  );

  test('database failure retains pending work until recovery', () async {
    final album = await Directory(p.join(files.music.path, 'album')).create();
    await File(p.join(album.path, 'song.wav')).writeAsBytes(shortWav());
    final library = await SqliteLibraryGateway.open(files.catalog);
    final database = sqlite3.open(p.join(files.catalog, 'library.sqlite'));
    try {
      database.execute('''
        CREATE TRIGGER reject_file_work BEFORE INSERT ON work
        WHEN NEW.kind='file'
        BEGIN SELECT RAISE(ABORT, 'Injected write failure'); END;
      ''');
      await library.importFolder(files.music.path);
      final failed = await waitForScan(library);
      expect(failed.sources.single.state, SourceScanState.failed);
      expect(failed.total, 0);
      expect(failed.sources.single.hasIssues, isFalse);
      expect(
        database.select('SELECT path FROM work').single['path'],
        album.path,
      );
      database.execute('DROP TRIGGER reject_file_work');
      await library.importFolder(files.music.path);
      final recovered = await waitForScan(library);
      expect(recovered.sources.single.state, SourceScanState.complete);
      expect(recovered.total, 1);
      expect(database.select('SELECT * FROM work'), isEmpty);
    } finally {
      database.close();
      await library.close();
    }
  });
}
