import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cedarflake_shizuku/features/library/adapters/library_artwork_cache.dart';
import 'package:cedarflake_shizuku/features/library/adapters/library_artwork_preview.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image;
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

void main() {
  late Directory scratch;
  late Directory directory;
  late Database database;

  setUp(() async {
    scratch = await Directory.systemTemp.createTemp('shizuku-artwork-test-');
    directory = await Directory(p.join(scratch.path, 'artwork')).create();
    database = sqlite3.open(p.join(scratch.path, 'library.sqlite'));
    database.execute('''
      CREATE TABLE tracks(id INTEGER PRIMARY KEY, title TEXT NOT NULL, artwork TEXT, artwork_revision INTEGER NOT NULL DEFAULT 0);
      CREATE INDEX tracks_artwork ON tracks(artwork);
    ''');
  });

  tearDown(() async {
    database.close();
    await scratch.delete(recursive: true);
  });

  bool active() => false;

  void publish(int id, String? artwork) {
    database.execute('INSERT OR REPLACE INTO tracks VALUES(?,?,?,?)', [
      id,
      'Song $id',
      artwork,
      libraryArtworkRevision,
    ]);
  }

  Future<String> seed(int id, int size) async {
    final file = File(p.join(directory.path, '$id.cover'));
    await file.writeAsBytes(Uint8List(size));
    publish(id, file.path);
    return file.path;
  }

  Future<({int bytes, int files})> usage() async {
    var bytes = 0;
    var files = 0;
    await for (final entry in directory.list(followLinks: false)) {
      if (entry is File) {
        bytes += await entry.length();
        files++;
      }
    }
    return (bytes: bytes, files: files);
  }

  test(
    'initialization removes orphans and temporary files within small limits',
    () async {
      await seed(1, 5);
      await seed(2, 5);
      await seed(3, 5);
      await File(p.join(directory.path, 'orphan.cover'))
          .writeAsBytes(Uint8List(7));
      await File(p.join(directory.path, 'interrupted.cover.tmp'))
          .writeAsBytes(Uint8List(6));
      final nested = await Directory(p.join(directory.path, 'unrelated'))
          .create();
      final unrelated = await File(p.join(nested.path, 'keep.txt'))
          .writeAsString('keep');
      final cache = LibraryArtworkCache(
        database,
        directory,
        maxBytes: 10,
        maxFiles: 2,
      );

      expect(await cache.initialize(active), isTrue);
      expect(await usage(), (bytes: 10, files: 2));
      expect(
        await File(p.join(directory.path, 'orphan.cover')).exists(),
        isFalse,
      );
      expect(
        await File(p.join(directory.path, 'interrupted.cover.tmp')).exists(),
        isFalse,
      );
      expect(await unrelated.readAsString(), 'keep');
      expect(database.select('SELECT title FROM tracks'), hasLength(3));
      expect(
        database.select('SELECT artwork FROM tracks WHERE artwork IS NULL'),
        hasLength(1),
      );
      for (final row in database.select(
        'SELECT artwork FROM tracks WHERE artwork IS NOT NULL',
      )) {
        expect(await File(row['artwork'] as String).exists(), isTrue);
      }
    },
  );

  test('every stored cover respects byte and file limits without an end-of-scan trim', () async {
    final cache = LibraryArtworkCache(
      database,
      directory,
      maxBytes: 12,
      maxFiles: 2,
    );
    for (var id = 1; id <= 12; id++) {
      final result = await cache.store('$id.cover', Uint8List(4), active);
      expect(result.failed, isFalse);
      expect(result.path, isNotNull);
      publish(id, result.path);
      final current = await usage();
      expect(current.bytes, lessThanOrEqualTo(12));
      expect(current.files, lessThanOrEqualTo(2));
    }
    expect(database.select('SELECT title FROM tracks'), hasLength(12));
    expect(
      database.select('SELECT artwork FROM tracks WHERE artwork IS NOT NULL'),
      hasLength(2),
    );
    expect(await usage(), (bytes: 8, files: 2));
    expect(
      database.select(
        'SELECT id FROM tracks WHERE artwork IS NULL AND artwork_revision=0',
      ),
      hasLength(10),
    );

    final reopened = LibraryArtworkCache(
      database,
      directory,
      maxBytes: 6,
      maxFiles: 1,
    );
    expect(await reopened.initialize(active), isTrue);
    expect(await usage(), (bytes: 4, files: 1));
  });

  test('previews retain first-frame alpha and bound decoded dimensions', () {
    final source = image.Image(width: 1024, height: 768, numChannels: 4)
      ..clear(image.ColorRgba8(30, 90, 140, 128));
    source.addFrame(
      image.Image(width: 1024, height: 768, numChannels: 4)
        ..clear(image.ColorRgba8(200, 0, 0, 255)),
    );
    final bytes = createLibraryArtworkPreview(
      image.encodePng(source),
      'image/png',
    );
    expect(bytes, isNotNull);
    expect(bytes!.length, lessThanOrEqualTo(libraryArtworkPreviewMaxBytes));
    final preview = image.decodePng(bytes)!;
    expect((preview.width, preview.height, preview.numFrames), (512, 384, 1));
    expect(preview.getPixel(0, 0).r, 30);
    expect(preview.getPixel(0, 0).a, 128);

    expect(
      createLibraryArtworkPreview(
        image.encodePng(image.Image(width: 4097, height: 1)),
        'image/png',
      ),
      isNull,
    );
    expect(
      createLibraryArtworkPreview(Uint8List(8 * 1024 * 1024 + 1), 'image/png'),
      isNull,
    );
    expect(
      createLibraryArtworkPreview(Uint8List.fromList([1, 2]), 'image/png'),
      isNull,
    );
  });

  test('large PNG previews fit the byte budget and JPEG uses its decoder', () {
    final random = Random(9);
    final source = image.Image(width: 512, height: 512, numChannels: 4);
    for (final pixel in source) {
      pixel.setRgba(
        random.nextInt(256),
        random.nextInt(256),
        random.nextInt(256),
        random.nextInt(256),
      );
    }
    final bytes = createLibraryArtworkPreview(
      image.encodePng(source),
      'image/png',
    );
    expect(bytes, isNotNull);
    expect(bytes!.length, lessThanOrEqualTo(libraryArtworkPreviewMaxBytes));
    expect(image.decodePng(bytes)!.width, lessThan(512));
    final jpeg = createLibraryArtworkPreview(
      File('test/fixtures/audio_metadata/cover.jpg').readAsBytesSync(),
      'image/jpeg',
    );
    expect(jpeg, isNotNull);
    expect(image.decodeJpg(jpeg!)!.width, lessThanOrEqualTo(512));
    expect(
      createLibraryArtworkPreview(Uint8List.fromList([255, 216]), 'image/jpeg'),
      isNull,
    );
  });

  test(
    'replacement reserves space for the temporary file before writing',
    () async {
      final path = await seed(1, 4);
      final cache = LibraryArtworkCache(
        database,
        directory,
        maxBytes: 8,
        maxFiles: 1,
      );
      expect(await cache.initialize(active), isTrue);
      bool observeBudget() {
        final files = directory
            .listSync(followLinks: false)
            .whereType<File>()
            .toList();
        expect(files.length, lessThanOrEqualTo(1));
        expect(
          files.fold<int>(0, (sum, file) => sum + file.lengthSync()),
          lessThanOrEqualTo(8),
        );
        return false;
      }

      final replacement = await cache.store(
        '1.cover',
        Uint8List(8),
        observeBudget,
      );
      expect(replacement, (path: path, failed: false));
      publish(1, replacement.path);
      expect(await usage(), (bytes: 8, files: 1));
      final smaller = await cache.store('1.cover', Uint8List(3), observeBudget);
      expect(smaller.path, path);
      expect(await usage(), (bytes: 3, files: 1));
    },
  );

  test(
    'cancellation retires temporary files and repeated resumes stay bounded',
    () async {
      final cache = LibraryArtworkCache(
        database,
        directory,
        maxBytes: 8,
        maxFiles: 2,
      );
      for (var id = 1; id <= 8; id++) {
        final temporary = File(p.join(directory.path, '$id.cover.tmp'));
        final result = await cache.store('$id.cover', Uint8List(4), () {
          return temporary.existsSync() && temporary.lengthSync() > 0;
        });
        expect(result, (path: null, failed: false));
        expect(await temporary.exists(), isFalse);
        expect(
          await File(p.join(directory.path, '$id.cover')).exists(),
          isFalse,
        );
        final afterCancellation = await usage();
        expect(afterCancellation.bytes, lessThanOrEqualTo(8));
        expect(afterCancellation.files, lessThanOrEqualTo(2));
        final stored = await cache.store('$id.cover', Uint8List(4), active);
        expect(stored.path, isNotNull);
        expect(stored.failed, isFalse);
        publish(id, stored.path);
        final current = await usage();
        expect(current.bytes, lessThanOrEqualTo(8));
        expect(current.files, lessThanOrEqualTo(2));
        expect(await cache.initialize(active), isTrue);
      }
      expect(database.select('SELECT title FROM tracks'), hasLength(8));
      for (final row in database.select(
        'SELECT artwork FROM tracks WHERE artwork IS NOT NULL',
      )) {
        expect(await File(row['artwork'] as String).exists(), isTrue);
      }
    },
  );

  test(
    'a blocked temporary path fails without removing directories or metadata',
    () async {
      publish(1, null);
      final blocked = await Directory(p.join(directory.path, '1.cover.tmp'))
          .create();
      final preserved = await File(p.join(blocked.path, 'keep.txt'))
          .writeAsString('keep');
      final cache = LibraryArtworkCache(
        database,
        directory,
        maxBytes: 8,
        maxFiles: 2,
      );

      expect(await cache.store('1.cover', Uint8List(4), active), (
        path: null,
        failed: true,
      ));
      expect(await preserved.readAsString(), 'keep');
      expect(database.select('SELECT title,artwork FROM tracks').single, {
        'title': 'Song 1',
        'artwork': null,
      });
      final next = await cache.store('2.cover', Uint8List(4), active);
      expect(next.path, isNotNull);
      expect(next.failed, isFalse);
      expect(await usage(), (bytes: 4, files: 1));
    },
  );

  test(
    'failed publication deletes its own temporary file and preserves metadata',
    () async {
      publish(1, null);
      final cache = LibraryArtworkCache(
        database,
        directory,
        maxBytes: 8,
        maxFiles: 2,
      );
      final temporary = File(p.join(directory.path, '1.cover.tmp'));
      final blocker = Directory(p.join(directory.path, '1.cover'));
      final result = await cache.store('1.cover', Uint8List(4), () {
        if (temporary.existsSync() &&
            temporary.lengthSync() > 0 &&
            !blocker.existsSync()) {
          blocker.createSync();
        }
        return false;
      });

      expect(result, (path: null, failed: true));
      expect(await temporary.exists(), isFalse);
      expect(await blocker.exists(), isTrue);
      expect(database.select('SELECT title,artwork FROM tracks').single, {
        'title': 'Song 1',
        'artwork': null,
      });
    },
  );

  test('cancelled initialization can retry and oversized writes keep existing covers', () async {
    final path = await seed(1, 4);
    final cache = LibraryArtworkCache(
      database,
      directory,
      maxBytes: 4,
      maxFiles: 1,
    );
    expect(await cache.initialize(() => true), isFalse);
    expect(await cache.store('new.cover', Uint8List(4), () => true), (
      path: null,
      failed: false,
    ));
    expect(await cache.initialize(active), isTrue);
    expect(await cache.store('new.cover', Uint8List(5), active), (
      path: null,
      failed: true,
    ));
    expect(await cache.store('../outside.cover', Uint8List(1), active), (
      path: null,
      failed: true,
    ));
    expect(await File(path).readAsBytes(), Uint8List(4));
    expect(
      database.select('SELECT artwork FROM tracks').single['artwork'],
      path,
    );
  });

  test(
    'database failures propagate before deleting a referenced cover',
    () async {
      final path = await seed(1, 4);
      final cache = LibraryArtworkCache(
        database,
        directory,
        maxBytes: 4,
        maxFiles: 1,
      );
      expect(await cache.initialize(active), isTrue);
      database.execute('''
      CREATE TRIGGER reject_artwork_update BEFORE UPDATE OF artwork ON tracks
      BEGIN SELECT RAISE(ABORT, 'Artwork reference update failed'); END;
    ''');

      await expectLater(
        cache.store('2.cover', Uint8List(4), active),
        throwsA(isA<SqliteException>()),
      );
      expect(await File(path).readAsBytes(), Uint8List(4));
      expect(
        database.select('SELECT artwork FROM tracks').single['artwork'],
        path,
      );
      expect(
        await File(p.join(directory.path, '2.cover.tmp')).exists(),
        isFalse,
      );
    },
  );

  test(
    'a failed cache can retry explicitly while metadata remains usable',
    () async {
      publish(1, null);
      final cache = LibraryArtworkCache(
        database,
        directory,
        maxBytes: 4,
        maxFiles: 1,
      );
      await directory.delete();
      expect(await cache.initialize(active), isFalse);
      expect(await cache.store('1.cover', Uint8List(4), active), (
        path: null,
        failed: true,
      ));
      expect(
        database.select('SELECT title FROM tracks').single['title'],
        'Song 1',
      );

      await directory.create();
      expect(await cache.initialize(active), isTrue);
      final result = await cache.store('1.cover', Uint8List(4), active);
      expect(result.failed, isFalse);
      expect(result.path, p.join(directory.path, '1.cover'));
      expect(await usage(), (bytes: 4, files: 1));
    },
  );

  test('linked files and directories remain untouched', () async {
    final original = await File(p.join(scratch.path, 'original.cover'))
        .writeAsBytes([1, 2, 3]);
    final link = Link(p.join(directory.path, 'linked.cover'));
    try {
      await link.create(original.path);
    } on FileSystemException catch (error) {
      if (Platform.isWindows && error.osError?.errorCode == 1314) {
        markTestSkipped(
          'Creating symbolic links requires Windows developer mode or privilege.',
        );
        return;
      }
      rethrow;
    }
    final cache = LibraryArtworkCache(
      database,
      directory,
      maxBytes: 1,
      maxFiles: 1,
    );
    expect(await cache.initialize(active), isTrue);
    expect(await cache.store('linked.cover', Uint8List(1), active), (
      path: null,
      failed: true,
    ));
    final temporaryLink = await Link(p.join(directory.path, 'new.cover.tmp'))
        .create(original.path);
    expect(await cache.store('new.cover', Uint8List(1), active), (
      path: null,
      failed: true,
    ));
    final externalDirectory = await Directory(p.join(scratch.path, 'source'))
        .create();
    final sourceFile = await File(p.join(externalDirectory.path, 'keep.txt'))
        .writeAsString('keep');
    final directoryLink = await Link(p.join(directory.path, 'folder.cover'))
        .create(externalDirectory.path);
    expect(await cache.store('folder.cover', Uint8List(1), active), (
      path: null,
      failed: true,
    ));
    expect(await link.exists(), isTrue);
    expect(await temporaryLink.exists(), isTrue);
    expect(await directoryLink.exists(), isTrue);
    expect(await original.readAsBytes(), [1, 2, 3]);
    expect(await sourceFile.readAsString(), 'keep');
  });
}
