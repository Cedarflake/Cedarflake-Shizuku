import 'dart:async';
import 'dart:typed_data';

import 'package:cedarflake_shizuku/features/playback/presentation/widgets/artwork_colors.dart';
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

  test('retains the displayed color while replacement artwork loads', () async {
    final requests = <Completer<int?>>[];
    final colors = ArtworkColors(
      extractSeed: (_) {
        final result = Completer<int?>();
        requests.add(result);
        return result.future;
      },
    );
    addTearDown(colors.dispose);
    final first = MemoryImage(Uint8List.fromList([1]));
    final second = MemoryImage(Uint8List.fromList([2]));
    final green = Colors.green.toARGB32();
    final orange = Colors.orange.toARGB32();
    final published = <int?>[];
    colors.addListener(() => published.add(colors.seed?.toARGB32()));

    colors.select(first);
    requests.single.complete(green);
    await Future<void>.delayed(Duration.zero);
    colors.select(null, loading: true);
    colors.select(second);
    expect(colors.seed?.toARGB32(), green);
    expect(published, [green]);

    requests.last.complete(orange);
    await Future<void>.delayed(Duration.zero);
    expect(published, [green, orange]);

    colors.select(null, loading: true);
    expect(colors.seed?.toARGB32(), orange);
    colors.select(null);
    expect(published, [green, orange, null]);
  });

  test(
    'failed extraction restores the application color after loading',
    () async {
      final requests = <Completer<int?>>[];
      final colors = ArtworkColors(
        extractSeed: (_) {
          final result = Completer<int?>();
          requests.add(result);
          return result.future;
        },
      );
      addTearDown(colors.dispose);
      final first = MemoryImage(Uint8List.fromList([1]));
      final broken = MemoryImage(Uint8List.fromList([2]));
      colors.select(first);
      requests.single.complete(Colors.green.toARGB32());
      await Future<void>.delayed(Duration.zero);

      colors.select(broken);
      expect(colors.seed?.toARGB32(), Colors.green.toARGB32());
      requests.last.completeError(StateError('Unreadable artwork'));
      await Future<void>.delayed(Duration.zero);
      expect(colors.seed, isNull);

      colors.select(first);
      expect(colors.seed?.toARGB32(), Colors.green.toARGB32());
      colors.select(broken);
      expect(colors.seed, isNull);
      expect(requests, hasLength(2));
    },
  );
}
