import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cedarflake_shizuku/app/activation/activation_controller.dart';
import 'package:cedarflake_shizuku/app/activation/native_activation_source.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('test/shizuku/activation');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  Map<String, Object> request(List<String> arguments) => {
    'arguments': arguments,
    'workingDirectory': r'C:\Music',
  };

  Future<void> pending() async {
    final reply = Completer<ByteData?>();
    await messenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(const MethodCall('pending')),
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
    'startup chooses the latest file and preserves it across focus requests',
    () async {
      messenger.setMockMethodCallHandler(
        channel,
        (call) async => [
          request(['first.flac']),
          request(['second.ogg']),
          request([]),
          request(['--unrelated-option']),
        ],
      );
      final opened = <ActivationRequest>[];
      final source = NativeActivationSource(channel: channel);
      addTearDown(source.dispose);

      await source.start((request) async => opened.add(request));

      expect(opened.single.audioPath, r'C:\Music\second.ogg');
    },
  );

  test(
    'a pending signal during ready drains after the startup request',
    () async {
      final ready = Completer<List<Object>>();
      final opened = <String?>[];
      final latest = Completer<void>();
      messenger.setMockMethodCallHandler(channel, (call) async {
        switch (call.method) {
          case 'ready':
            return ready.future;
          case 'takePending':
            return [
              request(['latest.opus']),
            ];
        }
        return null;
      });
      final source = NativeActivationSource(channel: channel);
      addTearDown(source.dispose);
      final starting = source.start((request) async {
        opened.add(request.audioPath);
        if (opened.length == 2) latest.complete();
      });

      await pending();
      expect(opened, isEmpty);
      ready.complete([
        request(['initial.mp3']),
      ]);
      await starting;
      await latest.future;

      expect(opened, [r'C:\Music\initial.mp3', r'C:\Music\latest.opus']);
    },
  );

  test(
    'another activation is delivered while the previous open is unfinished',
    () async {
      final firstOpen = Completer<void>();
      final latest = Completer<void>();
      final opened = <String?>[];
      messenger.setMockMethodCallHandler(
        channel,
        (call) async => [
          request([call.method == 'ready' ? 'first.wav' : 'second.wav']),
        ],
      );
      final source = NativeActivationSource(channel: channel);
      addTearDown(source.dispose);
      await source.start((request) {
        opened.add(request.audioPath);
        if (opened.length == 1) return firstOpen.future;
        latest.complete();
        return Future<void>.value();
      });

      await pending();
      await latest.future;

      expect(opened, [r'C:\Music\first.wav', r'C:\Music\second.wav']);
      firstOpen.complete();
    },
  );

  test(
    'closing waits for the native acknowledgement and stops dispatch',
    () async {
      final closing = Completer<void>();
      final calls = <String>[];
      final opened = <ActivationRequest>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        if (call.method == 'closing') {
          await closing.future;
          return null;
        }
        return <Object>[];
      });
      final source = NativeActivationSource(channel: channel);
      addTearDown(source.dispose);
      await source.start((request) async => opened.add(request));
      var finished = false;

      final stopping = source.beginClose().then((_) => finished = true);
      await pending();
      expect(finished, isFalse);
      expect(calls, ['ready', 'closing']);
      closing.complete();
      await stopping;

      expect(finished, isTrue);
      expect(opened, isEmpty);
    },
  );

  test(
    'disposing while ready is pending cannot publish a late activation',
    () async {
      final ready = Completer<List<Object>>();
      final opened = <ActivationRequest>[];
      messenger.setMockMethodCallHandler(channel, (_) => ready.future);
      final source = NativeActivationSource(channel: channel);
      final starting = source.start((request) async => opened.add(request));

      source.dispose();
      ready.complete([
        request(['late.aac']),
      ]);
      await starting;

      expect(opened, isEmpty);
    },
  );

  test(
    'invalid native payloads fail before any request is published',
    () async {
      messenger.setMockMethodCallHandler(
        channel,
        (_) async => [
          request(['valid.mp3']),
          {
            'arguments': [7],
            'workingDirectory': r'C:\Music',
          },
        ],
      );
      final opened = <ActivationRequest>[];
      final source = NativeActivationSource(channel: channel);
      addTearDown(source.dispose);

      await expectLater(
        source.start((request) async => opened.add(request)),
        throwsFormatException,
      );

      expect(opened, isEmpty);
    },
  );
}
