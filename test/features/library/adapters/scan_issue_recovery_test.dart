import 'dart:io';

import 'package:cedarflake_shizuku/features/library/adapters/catalog/sqlite_library_gateway.dart';
import 'package:cedarflake_shizuku/features/library/application/library_failure.dart';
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

  test('an equal-length replacement with the same time invalidates warnings and dismissals', () async {
    final library = await files.open();
    final stamp = DateTime.utc(2025);
    final audio = shortWav();
    final paths = [
      for (final name in ['pending', 'dismissed'])
        p.join(files.music.path, '$name.wav'),
    ];
    for (final path in paths) {
      final invalid = await File(path)
          .writeAsBytes(List.filled(audio.length, 0));
      await invalid.setLastModified(stamp);
    }
    final broken = (await files.scan(library)).sources.single;
    expect(broken.unplayableCount, 2);
    Future<void> replace(String path) async {
      final replacement = await File(
        p.join(files.scratch.path, 'replacement.wav'),
      ).writeAsBytes(audio);
      await replacement.setLastModified(stamp);
      await replacement.rename(path);
    }

    await replace(paths.first);
    expect(await library.cleanUnplayable(broken, expectedCount: 2), 1);
    expect((await files.scan(library)).tracks.single.path, paths.first);
    await replace(paths.last);
    final fixed = await files.scan(library);
    expect(fixed.tracks.map((track) => track.path), unorderedEquals(paths));
    expect(fixed.sources.single.hasIssues, isFalse);
  });

  test('pending review inspects only flagged files once and keeps broken track IDs for retry', () async {
    final old = File(p.join(files.music.path, 'old.wav'));
    await old.writeAsBytes(shortWav());
    final gateway = await SqliteLibraryGateway.open(files.catalog);
    await gateway.importFolder(files.music.path);
    final before = await waitForScan(gateway);
    await gateway.close();
    final original = before.tracks.single;
    await old.writeAsBytes([1, 2, 3]);
    final missed = File(p.join(files.music.path, '录音.wav'));
    await missed.writeAsBytes(shortWav());
    final broken = File(p.join(files.music.path, 'invalid.wav'));
    await broken.writeAsBytes([0, 1, 2, 3]);
    await File(p.join(files.music.path, 'unlisted.wav'))
        .writeAsBytes(shortWav());
    final db = sqlite3.open(p.join(files.catalog, 'library.sqlite'));
    try {
      for (final file in [
        old,
        missed,
        broken,
        File(p.join(files.music.path, 'offline.mp3')),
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
    final pending = sqlite3.open(p.join(files.catalog, 'library.sqlite'));
    pending.execute(
      "INSERT INTO issue_review SELECT source_id,path_key FROM issues WHERE code='inspection'",
    );
    pending.close();
    final library = await SqliteLibraryGateway.open(files.catalog);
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
      await old.writeAsBytes(shortWav());
      await library.retryTrack(original.id);
      final restored = (await library.snapshot()).tracks.singleWhere(
        (t) => t.id == original.id,
      );
      expect(restored.unplayable, isFalse);
      expect(
        (await library.scanIssues(original.sourceId!)).items
            .map((issue) => issue.path),
        unorderedEquals([broken.path, p.join(files.music.path, 'offline.mp3')]),
      );
    } finally {
      await library.close();
    }
  });

  test(
    'unplayable cleanup persists across rescans until the media changes',
    () async {
      final audio = shortWav();
      final existing = await File(p.join(files.music.path, 'old.wav'))
          .writeAsBytes(audio);
      final healthy = await File(p.join(files.music.path, 'keep.wav'))
          .writeAsBytes(audio);
      var library = await SqliteLibraryGateway.open(files.catalog);
      try {
        await library.importFolder(files.music.path);
        final initial = await waitForScan(library);
        final kept = initial.tracks.singleWhere((t) => t.path == healthy.path);
        await existing.writeAsBytes([1, 2, 3]);
        final rejected = await File(p.join(files.music.path, 'new.wav'))
            .writeAsBytes([4, 5, 6]);
        await library.importFolder(files.music.path);
        final damaged = await waitForScan(library);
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
        // A v6 dismissal predating physical file evidence must survive its
        // first new probe without reviving the warning.
        final legacy = sqlite3.open(files.database);
        try {
          legacy.execute(
            "UPDATE issues SET file_key=NULL,birth_ns=NULL,modified_ns=NULL WHERE code='dismissed'",
          );
        } finally {
          legacy.close();
        }
        library = await SqliteLibraryGateway.open(files.catalog);
        await library.importFolder(files.music.path);
        final rescanned = await waitForScan(library);
        expect(rescanned.tracks.single.id, kept.id);
        expect(rescanned.sources.single.hasIssues, isFalse);
        expect((await library.scanIssues(source.id)).items, isEmpty);

        await existing.writeAsBytes(audio);
        await rejected.writeAsBytes(audio);
        await library.importFolder(files.music.path);
        final restored = await waitForScan(library);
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
      final song = await File(p.join(files.music.path, 'song.wav'))
          .writeAsBytes(shortWav());
      final missing = await File(p.join(files.music.path, 'missing.wav'))
          .writeAsBytes(shortWav());
      final library = await SqliteLibraryGateway.open(files.catalog);
      try {
        await library.importFolder(files.music.path);
        final initial = await waitForScan(library);
        final original = initial.tracks.singleWhere((t) => t.path == song.path);
        await song.writeAsBytes([1, 2, 3]);
        await missing.writeAsBytes([4, 5, 6]);
        await library.importFolder(files.music.path);
        expect((await waitForScan(library)).sources.single.unplayableCount, 2);
        await missing.delete();
        await library.importFolder(files.music.path);
        final source = (await waitForScan(library)).sources.single;
        expect(source.unplayableCount, 1);

        await song.writeAsBytes(shortWav());
        expect(await library.cleanUnplayable(source, expectedCount: 1), isZero);
        await library.importFolder(files.music.path);
        final restored = await waitForScan(library);
        expect(restored.tracks.singleWhere((t) => t.playable).id, original.id);
        expect(
          restored.tracks.singleWhere((t) => t.missing).path,
          missing.path,
        );

        await song.writeAsBytes([1, 2, 3]);
        await library.importFolder(files.music.path);
        final confirmed = (await waitForScan(library)).sources.single;
        await files.music.rename(p.join(files.scratch.path, 'offline'));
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
      final existing = await File(p.join(files.music.path, 'old.wav'))
          .writeAsBytes(shortWav());
      final library = await SqliteLibraryGateway.open(files.catalog);
      try {
        await library.importFolder(files.music.path);
        final original = (await waitForScan(library)).tracks.single;
        await existing.writeAsBytes([1, 2, 3]);
        final missed = await File(p.join(files.music.path, 'missed.wav'))
            .writeAsBytes([1, 2, 3]);
        await library.importFolder(files.music.path);
        final damaged = await waitForScan(library);
        final source = damaged.sources.single;
        expect(damaged.tracks.single.unplayable, isTrue);
        expect(await library.retryScanIssues(source, path: missed.path), 1);
        await missed.writeAsBytes(shortWav());
        await existing.writeAsBytes(shortWav());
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
        final unrelated = await File(p.join(files.music.path, 'unlisted.wav'))
            .writeAsBytes(shortWav());
        expect(
          await library.retryScanIssues(source, path: unrelated.path),
          isZero,
        );
        expect((await library.snapshot()).total, 2);
        await files.music.rename(p.join(files.scratch.path, 'offline'));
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
      final other = await Directory(p.join(files.scratch.path, 'other'))
          .create();
      final otherSong = await File(p.join(other.path, 'other.wav'))
          .writeAsBytes([1, 2, 3]);
      final library = await SqliteLibraryGateway.open(files.catalog);
      final db = sqlite3.open(p.join(files.catalog, 'library.sqlite'));
      try {
        await library.importFolder(files.music.path);
        final source = (await waitForScan(library)).sources.single;
        await library.importFolder(other.path);
        final second = (await waitForScan(library)).sources.last;
        await otherSong.writeAsBytes(shortWav());
        final folder = await Directory(p.join(files.music.path, 'z-folder'))
            .create();
        final nested = await File(p.join(folder.path, '子项.wav'))
            .writeAsBytes(shortWav());
        await File(p.join(files.music.path, 'unlisted.wav'))
            .writeAsBytes(shortWav());
        db.execute("INSERT INTO work VALUES(?,?,'directory')", [
          source.id,
          files.music.path,
        ]);
        for (final path in [
          for (var i = 0; i < ScanIssuePage.size; i++)
            p.join(files.music.path, '$i.wav'),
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
        expect(
          db.select('SELECT path FROM work').single['path'],
          files.music.path,
        );
      } finally {
        db.close();
        await library.close();
      }
    },
  );

  test(
    'stop and close cancel only the issue retry and retain unfinished work',
    () async {
      final library = await SqliteLibraryGateway.open(files.catalog);
      try {
        await library.importFolder(files.music.path);
        final source = (await waitForScan(library)).sources.single;
        final db = sqlite3.open(p.join(files.catalog, 'library.sqlite'));
        try {
          for (var i = 0; i < 128; i++) {
            final path = p.join(files.music.path, '$i.wav');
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
        final reopened = await SqliteLibraryGateway.open(files.catalog);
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
}
