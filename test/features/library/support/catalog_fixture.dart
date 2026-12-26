import 'dart:io';

import 'package:cedarflake_shizuku/features/library/adapters/catalog/sqlite_library_gateway.dart';
import 'package:cedarflake_shizuku/features/library/domain/library_snapshot.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

class CatalogFixture {
  CatalogFixture._(this.scratch, this.music);

  final Directory scratch;
  final Directory music;
  String get catalog => p.join(scratch.path, 'catalog');
  String get database => p.join(catalog, 'library.sqlite');

  static Future<CatalogFixture> create() async {
    final temporary = await Directory.systemTemp.createTemp(
      'shizuku-library-test-',
    );
    final scratch = Directory(await temporary.resolveSymbolicLinks());
    addTearDown(() => scratch.delete(recursive: true));
    final music = await Directory(p.join(scratch.path, 'music')).create();
    return CatalogFixture._(scratch, music);
  }

  Future<LibrarySnapshot> scan(SqliteLibraryGateway library) async {
    await library.importFolder(music.path);
    return waitForScan(library);
  }

  Future<SqliteLibraryGateway> open() async {
    final gateway = await SqliteLibraryGateway.open(catalog);
    addTearDown(gateway.close);
    return gateway;
  }
}

Future<LibrarySnapshot> waitForScan(SqliteLibraryGateway gateway) async {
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
