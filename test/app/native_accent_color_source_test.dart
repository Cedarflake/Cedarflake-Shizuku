import 'dart:async';

import 'package:cedarflake_shizuku/app/appearance/native_accent_color_source.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('test/shizuku/system_theme');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  Future<void> publish(Object? packedColor) async {
    final reply = Completer<ByteData?>();
    await messenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(
        MethodCall('accentColorChanged', packedColor),
      ),
      reply.complete,
    );
    final data = await reply.future;
    if (data != null) channel.codec.decodeEnvelope(data);
  }

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    channel.setMethodCallHandler(null);
  });

  test(
    'initializes explicitly and follows valid native color changes',
    () async {
      var reads = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'getAccentColor');
        reads += 1;
        return 0x88445566;
      });
      final source = NativeAccentColorSource(channel: channel);
      addTearDown(source.dispose);
      expect(reads, 0);
      expect(source.value, const Color(0xFF0B57D0));

      await source.initialize();
      await source.initialize();
      expect(reads, 1);
      expect(source.value, const Color(0xFF445566));

      await publish(0xAA667788);
      expect(source.value, const Color(0xFF667788));
      await publish('invalid');
      expect(source.value, const Color(0xFF667788));
    },
  );

  test('a native change supersedes a pending initial read', () async {
    final initial = Completer<int>();
    messenger.setMockMethodCallHandler(channel, (_) => initial.future);
    final source = NativeAccentColorSource(channel: channel);
    addTearDown(source.dispose);
    final initialization = source.initialize();

    await publish(0xFF667788);
    initial.complete(0xFF112233);
    await initialization;
    expect(source.value, const Color(0xFF667788));
  });

  test('disposal rejects a late read and retires the native handler', () async {
    final initial = Completer<int>();
    messenger.setMockMethodCallHandler(channel, (_) => initial.future);
    final source = NativeAccentColorSource(channel: channel);
    final initialization = source.initialize();
    source.dispose();

    initial.complete(0xFF112233);
    await initialization;
    await publish(0xFF667788);
    expect(source.value, const Color(0xFF0B57D0));
  });
}
