import 'dart:io';

import 'package:cedarflake_shizuku/audio/artwork_preview.dart';
import 'package:cedarflake_shizuku/features/library/adapters/scanning/library_artwork_cache.dart';
import 'package:cedarflake_shizuku/features/library/adapters/catalog/sqlite_library_gateway.dart';
import 'package:cedarflake_shizuku/features/library/domain/library_snapshot.dart';
import 'package:crypto/crypto.dart';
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

  test('Missing covers recover through rescan without re-reading known empty artwork', () async {
    final song = await File('test/fixtures/audio_metadata/tagged.flac')
        .copy(p.join(files.music.path, 'covered.flac'));
    final plain = File(p.join(files.music.path, 'plain.wav'));
    await plain.writeAsBytes(shortWav());
    final original = await song.readAsBytes();
    final stat = await song.stat();
    final library = await SqliteLibraryGateway.open(files.catalog);
    final database = sqlite3.open(p.join(files.catalog, 'library.sqlite'));
    database.execute("INSERT INTO sources(id,path,path_key) VALUES(7,?,?)", [
      files.music.path,
      Platform.isWindows ? files.music.path.toLowerCase() : files.music.path,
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
      await library.importFolder(files.music.path);
      var snapshot = await waitForScan(library);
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
        await library.importFolder(files.music.path);
        snapshot = await waitForScan(library);
        covered = snapshot.tracks.singleWhere((track) => track.id == 42);
        expect(snapshot.sources.single.state, SourceScanState.complete);
        expect(snapshot.total, 2);
        expect(snapshot.sources.single.hasIssues, isFalse);
        expect(await File(covered.artworkPath!).exists(), isTrue);
        expect(
          await File(covered.artworkPath!).length(),
          lessThanOrEqualTo(artworkPreviewMaxBytes),
        );
      }
      expect(await song.readAsBytes(), original);
    } finally {
      database.close();
      await library.close();
    }
  });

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
      final song = await File(p.join(files.music.path, 'broken-cover.flac'))
          .writeAsBytes(bytes);
      final library = await SqliteLibraryGateway.open(files.catalog);
      try {
        await library.importFolder(files.music.path);
        final snapshot = await waitForScan(library);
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

  for (final useCaseVariant in [false, true]) {
    test(
      useCaseVariant
          ? 'Unicode Windows path casing retains identity when retrying artwork'
          : 'artwork write failure retains track metadata and reports an issue',
      () async {
        final root = useCaseVariant
            ? await Directory(p.join(files.music.path, 'ÄLBUM')).create()
            : files.music;
        final song = await File('test/fixtures/audio_metadata/tagged.flac')
            .copy(p.join(root.path, '星の航路.flac'));
        final cover = await File('test/fixtures/audio_metadata/cover.png')
            .readAsBytes();
        final digest = sha256.convert(
          createArtworkPreview(cover, 'image/png')!,
        );
        final library = await SqliteLibraryGateway.open(files.catalog);
        try {
          final occupied = Directory(
            p.join(files.catalog, 'artwork', '1-$digest.cover.tmp'),
          );
          await occupied.create();
          await library.importFolder(root.path);
          final snapshot = await waitForScan(library);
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
          final recovered = await waitForScan(library);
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
}
