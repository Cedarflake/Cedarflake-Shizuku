import 'package:cedarflake_shizuku/features/library/adapters/files/local_song_file_reader.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/metadata_fixture.dart';

void main() {
  test(
    'song information reads source parameters and releases the file',
    () async {
      final file = MetadataFixture().copy('tagged.flac');
      final original = file.readAsBytesSync();
      final info = (await readLocalSongFile(file.path))!;
      expect(info.tags?.title, '星の航路');
      expect(info.codec, 'flac');
      expect(info.bitDepth, 16);
      expect(info.channels, 2);
      expect(info.sampleRate, 48000);
      expect(info.durationMs, 3000);
      expect(info.size, original.length);
      expect(file.readAsBytesSync(), original);
      file.deleteSync();
      expect(await readLocalSongFile(file.path), isNull);
    },
  );
}
