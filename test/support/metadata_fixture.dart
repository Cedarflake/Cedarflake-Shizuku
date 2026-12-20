import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as paths;

class MetadataFixture {
  MetadataFixture() {
    addTearDown(() => directory.deleteSync(recursive: true));
  }

  final directory = Directory.systemTemp.createTempSync('shizuku_metadata_');

  File copy(String name) =>
      File(paths.join('test', 'fixtures', 'audio_metadata', name))
          .copySync(paths.join(directory.path, '音楽 – $name'));
}
