import 'dart:io';
import 'dart:typed_data';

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
        expect((await first.snapshot(0)).total, 0);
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
        'PRAGMA user_version=2; CREATE TABLE future_data(value TEXT);',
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
        expect(untouched.select('PRAGMA user_version').single.values.single, 2);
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
        expect(snapshot.issues, hasLength(1));
        expect(snapshot.tracks.single.title, '星の航路.wav');
        final id = snapshot.tracks.single.id;
        await library.importFolder(music.path);
        snapshot = await finished(library);
        expect(snapshot.total, 1);
        expect(snapshot.tracks.single.id, id);
        expect(await song.readAsBytes(), bytes);
        await library.close();
        library = await SqliteLibraryGateway.open(catalog);
        snapshot = await library.snapshot(0);
        expect(snapshot.tracks.single.id, id);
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
    '1000-entry import stops, reopens, resumes and bounds result pages',
    () async {
      final bytes = waveBytes();
      for (var index = 0; index < 1000; index++) {
        await File(p.join(music.path, 'track-$index.wav')).writeAsBytes(bytes);
      }
      var library = await SqliteLibraryGateway.open(catalog);
      try {
        await library.importFolder(music.path);
        final stopping = Stopwatch()..start();
        await library.stop();
        expect(stopping.elapsed, lessThan(const Duration(seconds: 1)));
        var snapshot = await library.snapshot(0);
        expect(snapshot.scanning, isFalse);
        await library.close();
        library = await SqliteLibraryGateway.open(catalog);
        await library.importFolder(music.path);
        snapshot = await finished(library);
        expect(snapshot.total, 1000);
        expect(snapshot.tracks, hasLength(100));
        final lastPage = await library.snapshot(9);
        expect(lastPage.tracks, hasLength(100));
        expect(lastPage.page, 9);
        expect(snapshot.sources.single.state, SourceScanState.complete);
      } finally {
        await library.close();
      }
    },
    timeout: const Timeout(Duration(seconds: 45)),
  );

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
}

Future<LibrarySnapshot> finished(SqliteLibraryGateway gateway) async {
  final deadline = DateTime.now().add(const Duration(seconds: 25));
  while (true) {
    final snapshot = await gateway.snapshot(0);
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
