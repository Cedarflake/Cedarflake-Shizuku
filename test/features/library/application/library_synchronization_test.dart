import 'dart:async';
import 'dart:io';

import 'package:cedarflake_shizuku/features/library/adapters/catalog/sqlite_library_gateway.dart';
import 'package:cedarflake_shizuku/features/library/adapters/scanning/source_watches.dart';
import 'package:cedarflake_shizuku/features/library/application/library_controller.dart';
import 'package:cedarflake_shizuku/features/library/application/library_failure.dart';
import 'package:cedarflake_shizuku/features/library/domain/library_snapshot.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../../../support/silent_wav.dart';
import '../support/catalog_fixture.dart';

void main() {
  late Directory scratch;
  late Directory root;
  late String catalog;
  late File song;

  setUp(() async {
    final temporary = await Directory.systemTemp.createTemp('shizuku-sync-');
    scratch = Directory(await temporary.resolveSymbolicLinks());
    root = await Directory(p.join(scratch.path, 'Music')).create();
    catalog = p.join(scratch.path, 'catalog');
    song = await File(p.join(root.path, 'first.wav')).writeAsBytes(shortWav());
  });
  tearDown(() => scratch.delete(recursive: true));

  test(
    'a same-size, same-time atomic replacement refreshes duration and identity',
    () async {
      final library = await SqliteLibraryGateway.open(catalog);
      addTearDown(library.close);
      final stamp = DateTime.utc(2025);
      await song.writeAsBytes(silentWav(seconds: 1, sampleRate: 16000));
      await song.setLastModified(stamp);
      await library.importFolder(root.path);
      final before = (await waitForScan(library)).tracks.single;
      final replacement = await File(p.join(scratch.path, 'replacement.wav'))
          .writeAsBytes(silentWav(seconds: 2, sampleRate: 8000));
      await replacement.setLastModified(stamp);
      expect(await replacement.length(), await song.length());
      expect(await replacement.lastModified(), await song.lastModified());
      await replacement.rename(song.path);
      await library.importFolder(root.path);
      final after = (await waitForScan(library)).tracks.single;
      expect(before.durationMs, 1000);
      expect(after.durationMs, 2000);
      expect(after.id, before.id);
      expect(after.identity!.key, before.identity!.key);
      expect(after.identity!.fileKey, isNot(before.identity!.fileKey));
    },
  );

  test('links protect only their former subtree while sibling deletions are reconciled', () async {
    final library = await SqliteLibraryGateway.open(catalog);
    addTearDown(library.close);
    final album = await Directory(p.join(root.path, 'album%_')).create();
    final child = await song.rename(p.join(album.path, 'first.wav'));
    final sibling = await File(p.join(root.path, 'album%_other.wav'))
        .writeAsBytes(shortWav());
    await library.importFolder(root.path);
    expect((await waitForScan(library)).tracks, hasLength(2));
    final away = await album.rename(p.join(scratch.path, 'away'));
    await Link(album.path).create(away.path);
    await Link(p.join(root.path, 'notes.txt'))
        .create(p.join(scratch.path, 'absent.txt'));
    await sibling.delete();
    await library.importFolder(root.path);
    final scan = await waitForScan(library);
    expect(scan.sources.single.missingCount, 1);
    expect(scan.tracks.singleWhere((t) => t.missing).path, sibling.path);
    expect(
      scan.tracks.singleWhere((t) => t.path == child.path).missing,
      isFalse,
    );
    expect(
      (await library.scanIssues(scan.sources.single.id)).items.single.path,
      album.path,
    );
    await library.cleanMissing(scan.sources.single.id);
    expect((await library.snapshot()).tracks.single.path, child.path);
    expect(await Link(album.path).target(), away.path);
  }, skip: Platform.isWindows);

  test('a full Linux watch budget schedules reconciliation and is released on close', () async {
    final child = await Directory(p.join(root.path, 'album')).create();
    final watches = SourceWatches(catalog, limit: 1, retry: Duration.zero);
    final reconcile = Completer<String?>();
    final subscription = watches.watch(root.path).listen((hint) {
      if (!reconcile.isCompleted) reconcile.complete(hint);
    });
    try {
      final scan = watches.begin(root.path)!;
      scan.observe(root.path);
      scan.observe(child.path);
      scan.finish();
      expect(
        await reconcile.future.timeout(const Duration(seconds: 3)),
        isNull,
      );
    } finally {
      await subscription.cancel();
    }
    expect(watches.begin(root.path), isNull);
    final added = watches
        .watch(child.path)
        .first
        .timeout(const Duration(seconds: 3));
    final file = await File(p.join(child.path, 'song.wav'))
        .writeAsBytes(shortWav());
    expect(await added, file.path);
  }, skip: !Platform.isLinux);

  test('Linux watches existing and renamed album folders and newly created descendants', () async {
    final album = await Directory(p.join(root.path, 'album')).create();
    await song.rename(p.join(album.path, 'first.wav'));
    final controller = LibraryController(
      () => SqliteLibraryGateway.open(catalog),
    );
    try {
      await controller.initialize();
      await controller.importFolder(root.path);
      await _until(controller, (s) => s.total == 1 && !s.scanning);
      final added = await File(p.join(album.path, 'added.wav'))
          .writeAsBytes(shortWav());
      final first = await _until(controller, (s) => s.total == 2);
      final id = first.tracks.singleWhere((t) => t.path == added.path).id;
      final renamed = await album.rename(p.join(root.path, 'renamed'));
      await _until(
        controller,
        (s) => s.tracks.any(
          (t) => t.id == id && t.path == p.join(renamed.path, 'added.wav'),
        ),
      );
      final child = await Directory(p.join(renamed.path, 'disc')).create();
      final newest = await File(p.join(child.path, 'inside.wav'))
          .writeAsBytes(shortWav());
      await _until(controller, (s) => s.total == 3);
      await newest.delete();
      await _until(
        controller,
        (s) => s.tracks.any((t) => t.path == newest.path && t.missing),
      );
    } finally {
      await controller.retire();
      controller.dispose();
    }
  }, skip: !Platform.isLinux);

  test(
    'watch preserves moves and retains a missing song until explicit cleanup',
    () async {
      final controller = LibraryController(
        () => SqliteLibraryGateway.open(catalog),
      );
      try {
        await controller.initialize();
        await controller.importFolder(root.path);
        final first = (await _until(
          controller,
          (s) => s.total == 1 && !s.scanning,
        )).tracks.single;
        final destination = await Directory(p.join(root.path, 'album'))
            .create();
        final moved = await song.rename(p.join(destination.path, 'moved.wav'));
        final renamed = await _until(
          controller,
          (s) => s.tracks.any((t) => t.path == moved.path),
        );
        expect(renamed.tracks.single.id, first.id);
        expect(renamed.tracks.single.identity!.key, first.identity!.key);
        final extra = await File(p.join(root.path, 'second.wav'))
            .writeAsBytes(shortWav());
        await _until(controller, (s) => s.total == 2);
        await moved.delete();
        final missing = await _until(
          controller,
          (s) => s.tracks.any((t) => t.id == first.id && t.missing),
        );
        expect(missing.total, 2);
        expect(missing.sources.single.missingCount, 1);
        expect(
          missing.tracks.singleWhere((t) => t.id == first.id).playable,
          isFalse,
        );
        await moved.writeAsBytes(shortWav());
        // The snapshot is stale at the point of cleanup. The file is present again.
        await controller.cleanMissing(first.sourceId!);
        final restored = await _until(
          controller,
          (s) => s.tracks.any((t) => t.id == first.id && t.playable),
        );
        expect(restored.total, 2);
        await extra.delete();
        await _until(
          controller,
          (s) => s.tracks.any((t) => t.path == extra.path && t.missing),
        );
        await controller.cleanMissing(first.sourceId!);
        expect(controller.snapshot.tracks.single.id, first.id);
        await controller.removeSource(first.sourceId!);
        expect(controller.snapshot.sources, isEmpty);
        expect(await moved.exists(), isTrue);
      } finally {
        await controller.retire();
        controller.dispose();
      }
    },
    skip: !Platform.isWindows,
  );

  test('offline source rejects cleanup and an unrelated root, then rebinds without losing IDs', () async {
    final library = await SqliteLibraryGateway.open(catalog);
    try {
      await library.importFolder(root.path);
      final first = (await waitForScan(library)).tracks.single;
      final moved = await root.rename(p.join(scratch.path, 'renamed'));
      await library.importFolder(root.path);
      final offline = await waitForScan(library);
      expect(offline.sources.single.state, SourceScanState.unavailable);
      expect(offline.tracks.single.missing, isTrue);
      await expectLater(
        library.cleanMissing(first.sourceId!),
        throwsA(isA<LibraryFailure>()),
      );
      final unrelated = await Directory(p.join(scratch.path, 'unrelated'))
          .create();
      await expectLater(
        library.relocateSource(first.sourceId!, unrelated.path),
        throwsA(LibraryFailure.mismatch),
      );
      expect((await library.snapshot()).sources.single.path, root.path);
      await library.relocateSource(first.sourceId!, moved.path);
      final after = (await waitForScan(library)).tracks.single;
      expect(after.sourceId, first.sourceId);
      expect(after.id, first.id);
      expect(after.path, p.join(moved.path, 'first.wav'));
      expect(after.identity!.key, first.identity!.key);
      expect(after.playable, isTrue);

      await root.create();
      await File(first.path).writeAsBytes(shortWav());
      await library.importFolder(root.path);
      final both = (await waitForScan(library)).tracks;
      final replacement = both.singleWhere((track) => track.path == first.path);
      expect(replacement.identity!.key, isNot(after.identity!.key));
      expect(replacement.identity!.legacyKey, isNull);
      expect(
        both.singleWhere((track) => track.id == first.id).identity!.key,
        first.identity!.key,
      );
    } finally {
      await library.close();
    }
  });

  test('a failed scan checkpoint rolls back a folder relocation', () async {
    final gateway = await SqliteLibraryGateway.open(catalog);
    final db = sqlite3.open(p.join(catalog, 'library.sqlite'));
    try {
      await gateway.importFolder(root.path);
      final original = (await waitForScan(gateway)).tracks.single;
      final target = await root.rename(p.join(scratch.path, 'moved'));
      db.execute('''
        CREATE TRIGGER reject_checkpoint BEFORE INSERT ON work
        BEGIN SELECT RAISE(ABORT, 'Injected checkpoint failure'); END;
      ''');
      await expectLater(
        gateway.relocateSource(original.sourceId!, target.path),
        throwsA(LibraryFailure.storage),
      );
      expect((await gateway.snapshot()).sources.single.path, root.path);
      expect(
        db.select('SELECT path FROM tracks').single['path'],
        original.path,
      );
      db.execute('DROP TRIGGER reject_checkpoint');
      await gateway.relocateSource(original.sourceId!, target.path);
      final rebound = (await waitForScan(gateway)).tracks.single;
      expect(rebound.identity!.key, original.identity!.key);
      expect(rebound.path, p.join(target.path, 'first.wav'));
    } finally {
      db.close();
      await gateway.close();
    }
  });

  test('an offline catalog wakes when the original folder returns and keeps watching', () async {
    final library = await SqliteLibraryGateway.open(catalog);
    final int sourceId;
    final Directory absent;
    try {
      await library.importFolder(root.path);
      sourceId = (await waitForScan(library)).sources.single.id;
      absent = await root.rename(p.join(scratch.path, 'absent'));
      // The volume went away after the cleanup dialog had already opened.
      await expectLater(
        library.cleanMissing(sourceId),
        throwsA(isA<LibraryFailure>()),
      );
      expect(
        (await library.snapshot()).sources.single.state,
        SourceScanState.unavailable,
      );
    } finally {
      await library.close();
    }

    final controller = LibraryController(
      () => SqliteLibraryGateway.open(catalog),
    );
    try {
      await controller.initialize();
      expect(controller.snapshot.tracks.single.missing, isTrue);
      final other = await Directory(p.join(scratch.path, 'another')).create();
      await controller.importFolder(other.path);
      await _until(controller, (s) => s.sources.length == 2 && !s.scanning);
      await controller.relocateSource(sourceId, other.path);
      expect(controller.failure, LibraryFailure.mismatch);
      expect(controller.snapshot.sources.first.path, root.path);
      await controller.refresh();

      await absent.rename(root.path);
      await _until(controller, (s) => s.tracks.single.playable);
      await File(p.join(root.path, 'after-reconnect.wav'))
          .writeAsBytes(shortWav());
      await _until(controller, (s) => s.total == 2);
    } finally {
      await controller.retire();
      controller.dispose();
    }
  }, skip: !Platform.isWindows);

  test(
    'continuing a checkpoint finds edits made while scanning was stopped',
    () async {
      final library = await SqliteLibraryGateway.open(catalog);
      try {
        await library.importFolder(root.path);
        final first = (await waitForScan(library)).tracks.single;
        final db = sqlite3.open(p.join(catalog, 'library.sqlite'));
        try {
          // The parent directory was fully enumerated before the durable stop.
          db.execute("UPDATE sources SET state='stopped' WHERE id=?", [
            first.sourceId,
          ]);
          db.execute("INSERT INTO work VALUES(?,?,'file')", [
            first.sourceId,
            first.path,
          ]);
        } finally {
          db.close();
        }
        await song.delete();
        final added = await File(p.join(root.path, 'later.wav'))
            .writeAsBytes(shortWav());
        await library.importFolder(root.path);
        final result = await waitForScan(library);
        expect(result.sources.single.state, SourceScanState.complete);
        expect(
          result.tracks.singleWhere((t) => t.id == first.id).missing,
          isTrue,
        );
        expect(result.tracks.singleWhere((t) => t.playable).path, added.path);
      } finally {
        await library.close();
      }
    },
  );

  test(
    'startup sees changes during shutdown without discarding missing tracks',
    () async {
      final library = await SqliteLibraryGateway.open(catalog);
      await library.importFolder(root.path);
      final original = (await waitForScan(library)).tracks.single;
      final id = original.id;
      await library.close();
      final db = sqlite3.open(p.join(catalog, 'library.sqlite'));
      try {
        // Simulate an exit that left an in-flight item on disk.
        db.execute("UPDATE sources SET state='scanning' WHERE id=?", [
          original.sourceId,
        ]);
        db.execute("INSERT INTO work VALUES(?,?,'file')", [
          original.sourceId,
          original.path,
        ]);
      } finally {
        db.close();
      }
      await File(p.join(root.path, 'added.wav')).writeAsBytes(shortWav());
      await song.delete();
      final controller = LibraryController(
        () => SqliteLibraryGateway.open(catalog),
      );
      try {
        await controller.initialize();
        final snapshot = await _until(
          controller,
          (s) => s.total == 2 && s.tracks.any((t) => t.id == id && t.missing),
        );
        expect(snapshot.sources.single.state, SourceScanState.complete);
        expect(
          snapshot.tracks.singleWhere((t) => t.playable).title,
          'added.wav',
        );
      } finally {
        await controller.retire();
        controller.dispose();
      }
    },
    skip: !Platform.isWindows,
  );
}

Future<LibrarySnapshot> _until(
  LibraryController controller,
  bool Function(LibrarySnapshot) ready,
) async {
  final result = Completer<LibrarySnapshot>();
  void observe() {
    if (result.isCompleted) return;
    if (controller.failure case final error?) {
      result.completeError(StateError(error.name));
    } else if (ready(controller.snapshot)) {
      result.complete(controller.snapshot);
    }
  }

  controller.addListener(observe);
  try {
    observe();
    return await result.future.timeout(const Duration(seconds: 12));
  } finally {
    controller.removeListener(observe);
  }
}
