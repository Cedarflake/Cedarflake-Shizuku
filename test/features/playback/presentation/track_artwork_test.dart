import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cedarflake_shizuku/app/presentation/shizuku_icon.dart';
import 'package:cedarflake_shizuku/features/playback/presentation/widgets/track_artwork.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image;
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'a cold detail cover retains the decoded bar artwork during flight',
    (tester) async {
      final image = await _fixture(tester);
      final small = await _source(21, image: image, pixels: 96);
      final large = await _source(
        22,
        provider: MemoryImage(small.bytes),
        pixels: 512,
      );
      final navigator = GlobalKey<NavigatorState>();
      Widget cover(double size, double decode) => Center(
        child: Hero(
          tag: 'cover',
          flightShuttleBuilder: TrackArtwork.buildHeroFlight,
          child: TrackArtwork(
            path: null,
            size: size,
            decodeSize: decode,
            bytes: small.bytes,
          ),
        ),
      );

      await tester.pumpWidget(
        MaterialApp(navigatorKey: navigator, home: cover(48, 96)),
      );
      await tester.pumpAndSettle();
      expect(_displayed(tester), [small.provider]);
      navigator.currentState!.push<void>(
        MaterialPageRoute(builder: (_) => cover(384, 512)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(_displayed(tester), contains(small.provider));
      expect(find.byType(ShizukuIcon), findsNothing);
      await tester.pumpAndSettle();
      expect(_displayed(tester), [small.provider]);
      expect(find.byType(ShizukuIcon), findsNothing);
      large.completer.complete(image);
      await tester.pumpAndSettle();
      expect(_displayed(tester), [large.provider]);
      navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(_displayed(tester), [small.provider]);
    },
  );

  testWidgets(
    'square crops preserve detail and aspect ratio without upscaling small covers',
    (tester) async {
      tester.view.devicePixelRatio = 1.25;
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      for (final (width, height, expected) in [
        (512, 288, (285, 160)),
        (288, 512, (160, 285)),
        (96, 54, (96, 54)),
      ]) {
        final bytes = image.encodePng(
          image.Image(width: width, height: height),
        );
        await tester.runAsync(
          () => precacheImage(
            TrackArtwork.coverProvider(MemoryImage(bytes), 160),
            tester.element(find.byType(MaterialApp)),
          ),
        );
        await tester.pumpWidget(_view(bytes: bytes));
        await tester.pumpAndSettle();
        final raster = tester.widget<RawImage>(find.byType(RawImage)).image!;
        expect((raster.width, raster.height), expected);
      }
    },
  );

  testWidgets(
    'keeps artwork through loading and transitions cached replacements',
    (tester) async {
      final image = await _fixture(tester);
      final first = await _source(1);
      final second = await _source(2, image: image);
      await tester.pumpWidget(_view(bytes: first.bytes));
      expect(find.byType(ShizukuIcon), findsOneWidget);
      first.completer.complete(image);
      await tester.pump();
      await tester.pump();
      expect(find.byType(ShizukuIcon), findsNothing);
      expect(_displayed(tester), [first.provider]);

      await tester.pumpWidget(_view(loading: true));
      expect(_displayed(tester), [first.provider]);
      await tester.pumpWidget(_view(bytes: second.bytes));
      expect(
        _displayed(tester),
        containsAll([first.provider, second.provider]),
      );
      for (final raster in tester.widgetList<RawImage>(find.byType(RawImage))) {
        expect(raster.image, isNotNull);
      }
      await tester.pumpAndSettle();
      expect(_displayed(tester), [second.provider]);

      await tester.pumpWidget(_view(loading: true));
      expect(_displayed(tester), [second.provider]);
      await tester.pumpWidget(_view());
      await tester.pumpAndSettle();
      expect(_displayed(tester), isEmpty);
      expect(find.byType(ShizukuIcon), findsOneWidget);
    },
  );

  testWidgets(
    'a burst of covers keeps an opaque frame and settles on the last request',
    (tester) async {
      final image = await _fixture(tester);
      final covers = [
        for (var i = 0; i < 4; i++) await _source(i, image: image),
      ];
      final layers = find.descendant(
        of: find.byType(TrackArtwork),
        matching: find.byType(FadeTransition),
      );
      await tester.pumpWidget(_view(bytes: covers.first.bytes));
      for (final index in [1, 2, 3, 1, 0, 3, 2]) {
        await tester.pumpWidget(_view(bytes: covers[index].bytes));
        for (var frame = 0; frame < 5; frame++) {
          await tester.pump(const Duration(milliseconds: 16));
          final visible = tester.widgetList<FadeTransition>(layers);
          expect(visible.any((layer) => layer.opacity.value == 1), isTrue);
          expect(_displayed(tester).length, lessThanOrEqualTo(3));
          expect(find.byType(ShizukuIcon), findsNothing);
        }
      }
      await tester.pumpAndSettle();
      expect(_displayed(tester), [covers[2].provider]);

      await tester.pumpWidget(_view(bytes: covers[1].bytes));
      await tester.pump(const Duration(milliseconds: 170));
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(reduceMotion: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await tester.pump();
      expect(_displayed(tester), [covers[1].provider]);
      await tester.pumpWidget(_view());
      expect(_displayed(tester), isEmpty);
      expect(find.byType(ShizukuIcon), findsOneWidget);
    },
  );

  testWidgets('a pending cover cannot promote an unseen superseded image', (
    tester,
  ) async {
    final image = await _fixture(tester);
    final a = await _source(1, image: image);
    final b = await _source(2, image: image);
    final skipped = await _source(3, image: image);
    final pending = await _source(4);
    await tester.pumpWidget(_view(bytes: a.bytes));
    await tester.pumpWidget(_view(bytes: b.bytes));
    await tester.pump(const Duration(milliseconds: 70));
    await tester.pumpWidget(_view(bytes: skipped.bytes));
    await tester.pumpWidget(_view(bytes: pending.bytes));
    await tester.pumpAndSettle();
    expect(_displayed(tester), [a.provider]);
    pending.completer.complete(image);
    await tester.pumpAndSettle();
    expect(_displayed(tester), [pending.provider]);
  });

  testWidgets(
    'ignores superseded frames and detaches pending images on disposal',
    (tester) async {
      final image = await _fixture(tester);
      final first = await _source(1, image: image);
      final superseded = await _source(2);
      final latest = await _source(3);
      final abandoned = await _source(4);
      await tester.pumpWidget(_view(bytes: first.bytes));
      await tester.pumpWidget(_view(bytes: superseded.bytes));
      expect(_displayed(tester), [first.provider]);
      await tester.pumpWidget(_view(loading: true));
      superseded.completer.complete(image);
      await tester.pump();
      expect(_displayed(tester), [first.provider]);

      await tester.pumpWidget(_view(bytes: latest.bytes));
      latest.completer.complete(image);
      await tester.pumpAndSettle();
      expect(_displayed(tester), [latest.provider]);

      final cacheListeners = abandoned.completer.listenerCount;
      await tester.pumpWidget(_view(bytes: abandoned.bytes));
      expect(abandoned.completer.listenerCount, cacheListeners + 1);
      await tester.pumpWidget(const SizedBox());
      expect(abandoned.completer.listenerCount, cacheListeners);
      abandoned.completer.complete(image);
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'uses local artwork after embedded failure and clears confirmed errors',
    (tester) async {
      final image = await _fixture(tester);
      final first = await _source(1, image: image);
      final broken = await _source(2);
      const path = 'test/fixtures/audio_metadata/cover.png';
      final local = await _source(
        3,
        image: image,
        provider: FileImage(File(path)),
      );
      final missing = await _source(4);
      await tester.pumpWidget(_view(bytes: first.bytes));
      await tester.pumpWidget(_view(bytes: broken.bytes, path: path));
      broken.completer.fail();
      await tester.pumpAndSettle();
      expect(_displayed(tester), [local.provider]);

      await tester.pumpWidget(_view(bytes: missing.bytes));
      expect(_displayed(tester), [local.provider]);
      missing.completer.fail();
      await tester.pumpAndSettle();
      expect(_displayed(tester), isEmpty);
      expect(find.byType(ShizukuIcon), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

Widget _view({Uint8List? bytes, String? path, bool loading = false}) =>
    MaterialApp(
      home: Center(
        child: TrackArtwork(
          path: path,
          bytes: bytes,
          loading: loading,
          size: 128,
        ),
      ),
    );

List<ImageProvider> _displayed(WidgetTester tester) => tester
    .widgetList<Image>(find.byType(Image))
    .map((image) => image.image)
    .where((provider) => provider is! AssetImage)
    .toList();

Future<ui.Image> _fixture(WidgetTester tester) async {
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetDevicePixelRatio);
  final image = await tester.runAsync(() async {
    final codec = await ui.instantiateImageCodec(
      File('test/fixtures/audio_metadata/cover.png').readAsBytesSync(),
    );
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  });
  if (image == null) throw StateError('Missing artwork fixture');
  addTearDown(image.dispose);
  return image;
}

Future<({Uint8List bytes, ImageProvider provider, _ImageCompleter completer})>
_source(
  int id, {
  ui.Image? image,
  ImageProvider? provider,
  int pixels = 128,
}) async {
  final bytes = Uint8List.fromList([id]);
  final resized = TrackArtwork.coverProvider(
    provider ?? MemoryImage(bytes),
    pixels,
  );
  final key = await resized.obtainKey(ImageConfiguration.empty);
  final completer = _ImageCompleter();
  final cache = PaintingBinding.instance.imageCache;
  cache.putIfAbsent(key, () => completer);
  addTearDown(() => cache.evict(key));
  if (image != null) completer.complete(image);
  return (bytes: bytes, provider: resized, completer: completer);
}

class _ImageCompleter extends ImageStreamCompleter {
  int listenerCount = 0;

  void complete(ui.Image image) => setImage(ImageInfo(image: image.clone()));
  void fail() => reportError(exception: StateError('Unreadable artwork'));

  @override
  void addListener(ImageStreamListener listener) {
    listenerCount++;
    super.addListener(listener);
  }

  @override
  void removeListener(ImageStreamListener listener) {
    listenerCount--;
    super.removeListener(listener);
  }
}
