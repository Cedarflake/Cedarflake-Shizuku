import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_color_utilities/material_color_utilities.dart';
import 'package:material_ui/material_ui.dart';

/// One active extraction and one latest request; shared by the two listening surfaces.
class ArtworkColors extends ChangeNotifier {
  ArtworkColors({Future<int?> Function(ImageProvider)? extractSeed})
    : _extract = extractSeed ?? _extractSeed;
  final Future<int?> Function(ImageProvider) _extract;
  ImageProvider? _provider;
  Color? _seed;
  bool _closed = false;
  Future<void>? _work;
  final _cache = <ImageProvider, Color?>{};
  Color? get seed => _seed;

  void select(ImageProvider? provider, {bool loading = false}) {
    if (_closed) return;
    _provider = provider;
    if (provider == null) {
      if (!loading) _publish(null);
    } else if (_cache.containsKey(provider)) {
      _publish(_cache[provider]);
    } else {
      _schedule();
    }
  }

  void _publish(Color? seed) {
    if (_seed == seed) return;
    _seed = seed;
    notifyListeners();
  }

  void _schedule() {
    if (_work != null || _closed) return;
    _work = _load().whenComplete(() {
      _work = null;
      final provider = _provider;
      if (!_closed && provider != null && !_cache.containsKey(provider)) {
        _schedule();
      }
    });
  }

  Future<void> _load() async {
    final provider = _provider;
    if (provider == null) return;
    Color? color;
    try {
      final argb = await _extract(provider);
      if (argb != null) color = Color(argb);
    } catch (_) {
      // Unavailable or undecodable covers retain the inherited application theme.
    }
    if (_closed) return;
    if (_cache.length == 4) _cache.remove(_cache.keys.first);
    _cache[provider] = color;
    if (provider == _provider) _publish(color);
  }

  @override
  void dispose() {
    _closed = true;
    _cache.clear();
    super.dispose();
  }
}

Future<int?> _extractSeed(ImageProvider provider) async {
  final stream = ResizeImage(
    provider,
    width: 112,
    height: 112,
    policy: ResizeImagePolicy.fit,
    allowUpscaling: false,
  ).resolve(ImageConfiguration.empty);
  final ready = Completer<ImageInfo>();
  late ImageStreamListener listener;
  listener = ImageStreamListener(
    (info, _) {
      stream.removeListener(listener);
      if (ready.isCompleted) {
        info.dispose();
      } else {
        ready.complete(info);
      }
    },
    onError: (Object error, StackTrace? stack) {
      stream.removeListener(listener);
      if (!ready.isCompleted) ready.completeError(error, stack);
    },
  );
  final timeout = Timer(const Duration(seconds: 5), () {
    stream.removeListener(listener);
    if (!ready.isCompleted) {
      ready.completeError(TimeoutException('Artwork decode'));
    }
  });
  stream.addListener(listener);
  ImageInfo? info;
  try {
    info = await ready.future;
    final bytes = await info.image.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    );
    if (bytes == null) return null;
    return await compute(_scorePixels, bytes.buffer.asUint8List());
  } finally {
    timeout.cancel();
    stream.removeListener(listener);
    info?.dispose();
  }
}

Future<int?> _scorePixels(Uint8List bytes) async {
  final pixels = <int>[];
  for (var i = 0; i + 3 < bytes.length; i += 4) {
    if (bytes[i + 3] < 128) continue;
    pixels.add(0xff000000 | bytes[i] << 16 | bytes[i + 1] << 8 | bytes[i + 2]);
  }
  if (pixels.isEmpty) return null;
  final result = await QuantizerCelebi().quantize(pixels, 128);
  return Score.score(result.colorToCount, desired: 1).first;
}

class ArtworkTheme extends StatelessWidget {
  const ArtworkTheme({required this.colors, required this.child, super.key});
  final ArtworkColors colors;
  final Widget child;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: colors,
    builder: (context, _) {
      final inherited = Theme.of(context);
      final seed = colors.seed;
      final scheme = seed == null
          ? inherited.colorScheme
          : ColorScheme.fromSeed(
              seedColor: seed,
              brightness: inherited.brightness,
              dynamicSchemeVariant: DynamicSchemeVariant.content,
            );
      return AnimatedTheme(
        data: inherited.copyWith(
          colorScheme: scheme,
          textTheme: inherited.textTheme.apply(
            bodyColor: scheme.onSurface,
            displayColor: scheme.onSurface,
          ),
        ),
        duration:
            MediaQuery.disableAnimationsOf(context) ||
                MediaQuery.reduceMotionOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 300),
        child: child,
      );
    },
  );
}
