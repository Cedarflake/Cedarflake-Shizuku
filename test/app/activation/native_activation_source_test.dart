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
    'startup delivers all launch arguments in a single ordered batch',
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
      final batches = <List<ActivationRequest>>[];
      final source = NativeActivationSource(channel: channel);
      addTearDown(source.dispose);

      await source.start((batch) async => batches.add(batch));

      final batch = batches.single;
      expect(batch.map((request) => request.arguments), [
        ['first.flac'],
        ['second.ogg'],
        <String>[],
        ['--unrelated-option'],
      ]);
      expect(batch.first.workingDirectory, r'C:\Music');
      expect(batch.clear, throwsUnsupportedError);
      expect(batch.first.arguments.clear, throwsUnsupportedError);
    },
  );

  test(
    'a pending signal during ready drains after the startup request',
    () async {
      final ready = Completer<List<Object>>();
      final opened = <String>[];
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
      final starting = source.start((batch) async {
        opened.add(batch.single.arguments.single);
        if (opened.length == 2) latest.complete();
      });

      await pending();
      expect(opened, isEmpty);
      ready.complete([
        request(['initial.mp3']),
      ]);
      await starting;
      await latest.future;

      expect(opened, ['initial.mp3', 'latest.opus']);
    },
  );

  test(
    'another activation is delivered while the previous open is unfinished',
    () async {
      final firstOpen = Completer<void>();
      final latest = Completer<void>();
      final opened = <String>[];
      messenger.setMockMethodCallHandler(
        channel,
        (call) async => [
          request([call.method == 'ready' ? 'first.wav' : 'second.wav']),
        ],
      );
      final source = NativeActivationSource(channel: channel);
      addTearDown(source.dispose);
      await source.start((batch) {
        opened.add(batch.single.arguments.single);
        if (opened.length == 1) return firstOpen.future;
        latest.complete();
        return Future<void>.value();
      });

      await pending();
      await latest.future;

      expect(opened, ['first.wav', 'second.wav']);
      firstOpen.complete();
    },
  );

  test(
    'closing waits for the native acknowledgement and stops dispatch',
    () async {
      final closing = Completer<void>();
      final calls = <String>[];
      final batches = <List<ActivationRequest>>[];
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
      await source.start((batch) async => batches.add(batch));
      var finished = false;

      final stopping = source.beginClose().then((_) => finished = true);
      await pending();
      expect(finished, isFalse);
      expect(calls, ['ready', 'closing']);
      closing.complete();
      await stopping;

      expect(finished, isTrue);
      expect(batches, isEmpty);
    },
  );

  test(
    'disposing while ready is pending cannot publish a late activation',
    () async {
      final ready = Completer<List<Object>>();
      final batches = <List<ActivationRequest>>[];
      messenger.setMockMethodCallHandler(channel, (_) => ready.future);
      final source = NativeActivationSource(channel: channel);
      final starting = source.start((batch) async => batches.add(batch));

      source.dispose();
      ready.complete([
        request(['late.aac']),
      ]);
      await starting;

      expect(batches, isEmpty);
    },
  );

  test(
    'malformed and oversized payloads fail before any batch is published',
    () async {
      for (final payload in [
        [
          request(['valid.mp3']),
          {
            'arguments': [7],
            'workingDirectory': r'C:\Music',
          },
        ],
        List.filled(33, request([])),
        [request(List.filled(65, 'song.ogg'))],
      ]) {
        messenger.setMockMethodCallHandler(channel, (_) async => payload);
        final batches = <List<ActivationRequest>>[];
        final source = NativeActivationSource(channel: channel);
        try {
          await expectLater(
            source.start((batch) async => batches.add(batch)),
            throwsFormatException,
          );
          expect(batches, isEmpty);
        } finally {
          source.dispose();
        }
      }
    },
  );
}
