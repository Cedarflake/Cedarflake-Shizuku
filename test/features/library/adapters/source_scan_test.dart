import 'dart:async';
import 'dart:io';

import 'package:cedarflake_shizuku/features/library/adapters/catalog/catalog_job.dart';
import 'package:cedarflake_shizuku/features/library/adapters/catalog/catalog_reader.dart';
import 'package:cedarflake_shizuku/features/library/adapters/catalog/library_schema.dart';
import 'package:cedarflake_shizuku/features/library/adapters/catalog/source_catalog.dart';
import 'package:cedarflake_shizuku/features/library/adapters/scanning/library_artwork_cache.dart';
import 'package:cedarflake_shizuku/features/library/application/library_failure.dart';
import 'package:cedarflake_shizuku/features/library/domain/library_snapshot.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../../../support/silent_wav.dart';
import '../support/catalog_fixture.dart';

void main() {
  late CatalogFixture files;
  late Directory art;
  late Database db;
  late SourceCatalog catalog;
  late CatalogReader reader;
  late LibraryArtworkCache cache;

  setUp(() async {
    files = await CatalogFixture.create();
    art = await Directory(p.join(files.catalog, 'artwork'))
        .create(recursive: true);
    db = openLibraryDatabase(files.database);
    addTearDown(db.close);
    catalog = SourceCatalog(db);
    reader = CatalogReader(db);
    cache = LibraryArtworkCache(db, art);
  });

  void publish({required bool tracksChanged}) {
    if (tracksChanged) reader.invalidateTracks();
  }

  Future<SourceSummary> scan(bool Function(SourceSummary) stop) async {
    final source = catalog.beginScan(files.music.path).source;
    late CatalogJob job;
    job = CatalogJob(catalog, cache, publish, () {
      final current = reader
          .sources(checkedOnResume: job.checkedOnResume)
          .single;
      if (stop(current)) unawaited(job.cancel());
    });
    try {
      await job.scan(source);
    } finally {
      job.finish();
    }
    expect(job.checkedOnResume, isNull);
    return reader.sources().single;
  }

  test(
    'a stopped directory can resume on either side of its checkpoint',
    () async {
      for (var i = 0; i < 140; i++) {
        await Directory(p.join(files.music.path, 'disc $i')).create();
      }
      final song = File(p.join(files.music.path, 'original.wav'));
      await song.writeAsBytes(shortWav());

      // Stop after discovering some children but before retiring the parent.
      final partial = await scan((s) => s.visited == 0);
      expect(partial.state, SourceScanState.stopped);
      final work = db.select('SELECT path FROM work').map((row) => row['path']);
      expect(work, contains(files.music.path));
      expect(work.length, inExclusiveRange(2, 142));

      // Resuming the parent must not duplicate pending entries. Stop again
      // after it retires, then add a song outside the remaining directories.
      final stopped = await scan((s) => s.visited == 1);
      expect(stopped.state, SourceScanState.stopped);
      expect(db.select('SELECT path FROM work'), hasLength(141));
      final lateSong = File(p.join(files.music.path, 'late.wav'));
      await lateSong.writeAsBytes(shortWav());

      final checks = <int>[];
      final complete = await scan((s) {
        if (s.checkedOnResume case final count?) checks.add(count);
        return false;
      });
      expect(complete.state, SourceScanState.complete);
      expect(complete.visited, 142);
      expect(checks, isNotEmpty);
      expect(checks.last, 143);
      expect(db.select('SELECT path FROM work'), isEmpty);
      expect(
        reader.snapshot().tracks!.map((t) => t.path),
        unorderedEquals([song.path, lateSong.path]),
      );

      // A stop during verification leaves no manual work. A new import must
      // walk the root again, even if both saved tracks are already present.
      await scan((s) => s.visited == 1);
      expect(reader.snapshot().tracks, isNull);
      final interrupted = await scan((s) => s.checkedOnResume == 1);
      expect(interrupted.state, SourceScanState.stopped);
      expect(db.select('SELECT path FROM work'), isEmpty);
      final third = File(p.join(files.music.path, 'after-stop.wav'));
      await third.writeAsBytes(shortWav());
      final fresh = await scan((s) {
        expect(s.checkedOnResume, isNull);
        return false;
      });
      expect(fresh.state, SourceScanState.complete);
      expect(
        reader.snapshot().tracks!.map((t) => t.path),
        unorderedEquals([song.path, lateSong.path, third.path]),
      );
    },
  );

  test(
    'resuming a partial root uses the current paths and entry types',
    () async {
      for (var i = 0; i < 70; i++) {
        await File(p.join(files.music.path, '$i.wav')).writeAsBytes(shortWav());
      }
      await scan((_) => false);
      final original = reader.snapshot().tracks!;
      expect(original, hasLength(70));
      final stopped = await scan((s) => s.visited == 0);
      expect(stopped.state, SourceScanState.stopped);
      final pending = db.select(
        "SELECT path FROM work WHERE kind='file' LIMIT 2",
      );
      expect(pending, hasLength(2));
      final removed = pending.first['path'] as String;
      final replaced = pending.last['path'] as String;
      for (final path in [removed, replaced]) {
        await File(path).rename(p.join(files.scratch.path, p.basename(path)));
      }
      await Directory(replaced).create();
      final nested = await File(p.join(replaced, 'nested.wav'))
          .writeAsBytes(shortWav());

      final complete = await scan((_) => false);
      expect(complete.state, SourceScanState.complete);
      final refreshed = reader.snapshot().tracks;
      expect(refreshed, hasLength(original.length + 1));
      final tracks = refreshed!;
      expect(
        tracks.where((t) => t.playable).map((t) => t.path),
        contains(nested.path),
      );
      expect(
        tracks.where((t) => t.missing).map((t) => t.id),
        unorderedEquals(
          original
              .where((t) => t.path == removed || t.path == replaced)
              .map((t) => t.id),
        ),
      );
      expect(complete.hasIssues, isFalse);
      expect(db.select('SELECT 1 FROM work'), isEmpty);
    },
  );

  Future<File> prepareEviction() async {
    final song = File(p.join(files.music.path, 'song.wav'));
    await song.writeAsBytes(shortWav());
    await scan((_) => false);
    final cover = File(p.join(art.path, 'old.cover'));
    await cover.writeAsBytes(List.filled(16, 0));
    db.execute('UPDATE tracks SET artwork=?,artwork_revision=?', [
      cover.path,
      libraryArtworkRevision,
    ]);
    expect(reader.snapshot().tracks!.single.artworkPath, cover.path);

    cache = LibraryArtworkCache(db, art, maxBytes: 4);
    return cover;
  }

  test('stopping before the first song publishes evicted artwork', () async {
    final cover = await prepareEviction();
    final stopped = await scan((s) => s.visited == 1);
    expect(stopped.state, SourceScanState.stopped);
    expect(await cover.exists(), isFalse);
    expect(reader.snapshot().tracks!.single.artworkPath, isNull);
  });

  test(
    'cancelling an issue retry publishes artwork evicted during setup',
    () async {
      final cover = await prepareEviction();
      final id = reader.sources().single.id;
      catalog.issue(
        id,
        p.join(files.music.path, 'bad.wav'),
        ScanIssueKind.inspection,
      );
      final source = reader.sources().single;
      final job = CatalogJob(catalog, cache, publish, () {});
      final changes = db.updatesSync.listen((change) {
        if (change.tableName == 'tracks') unawaited(job.cancel());
      });
      try {
        await expectLater(
          job.retryIssues(source, null),
          throwsA(LibraryFailure.stopped),
        );
      } finally {
        job.finish();
        await changes.cancel();
      }
      expect(await cover.exists(), isFalse);
      final refreshed = reader.snapshot().tracks;
      expect(refreshed, hasLength(1));
      expect(refreshed!.single.artworkPath, isNull);
      expect(reader.issues(id, 0).items, hasLength(1));
    },
  );

  test('a returning folder refreshes unchanged songs marked offline', () async {
    final song = File(p.join(files.music.path, 'song.wav'));
    await song.writeAsBytes(shortWav());
    final initial = await scan((_) => false);
    catalog.setState(initial.id, SourceScanState.unavailable);
    final offline = reader.snapshot().tracks!.single;
    expect(offline.missing, isTrue);

    final returned = await scan((_) => false);
    expect(returned.state, SourceScanState.complete);
    final online = reader.snapshot().tracks!.single;
    expect(online.id, offline.id);
    expect(online.missing, isFalse);
  });
}
