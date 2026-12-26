import 'dart:async';
import 'dart:io';

import 'package:cedarflake_shizuku/features/library/adapters/catalog/sqlite_library_gateway.dart';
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
    scratch = await Directory.systemTemp.createTemp('shizuku-sync-');
    root = await Directory(p.join(scratch.path, 'Music')).create();
    catalog = p.join(scratch.path, 'catalog');
    song = await File(p.join(root.path, 'first.wav')).writeAsBytes(shortWav());
  });
  tearDown(() => scratch.delete(recursive: true));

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
