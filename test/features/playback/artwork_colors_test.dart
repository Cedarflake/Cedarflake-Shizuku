import 'dart:async';
import 'dart:typed_data';

import 'package:cedarflake_shizuku/features/playback/presentation/artwork_colors.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test(
    'returning to an in-flight cover publishes it without duplicate work',
    () async {
      final requests = <Completer<int?>>[];
      final colors = ArtworkColors(
        extractSeed: (_) {
          final result = Completer<int?>();
          requests.add(result);
          return result.future;
        },
      );
      final first = MemoryImage(Uint8List.fromList([1]));
      final second = MemoryImage(Uint8List.fromList([2]));
      colors.select(first);
      colors.select(second);
      colors.select(first);
      expect(requests, hasLength(1));
      requests.single.complete(Colors.green.toARGB32());
      await Future<void>.delayed(Duration.zero);
      expect(colors.seed?.toARGB32(), Colors.green.toARGB32());
      colors.select(second);
      colors.select(null);
      requests.last.complete(Colors.orange.toARGB32());
      await Future<void>.delayed(Duration.zero);
      expect(colors.seed, isNull);
      colors.select(second);
      expect(colors.seed?.toARGB32(), Colors.orange.toARGB32());
      expect(requests, hasLength(2));
      colors.dispose();
    },
  );
}
