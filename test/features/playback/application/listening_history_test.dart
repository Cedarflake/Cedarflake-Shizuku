import 'dart:async';

import 'package:cedarflake_shizuku/features/playback/application/listening/listening_history.dart';
import 'package:cedarflake_shizuku/features/playback/domain/listening_progress.dart';
import 'package:flutter_test/flutter_test.dart';

ListeningEvent _listen(int pass) => (
  token: 'song',
  path: 'song.wav',
  pass: pass,
  recentAt: pass,
  increment: true,
);

class _Store implements ListeningStore {
  final attempts = <int>[];
  final saved = <int>[];
  Future<void> Function()? beforeWrite;

  @override
  Future<void> recordListening(ListeningEvent event) async {
    attempts.add(event.pass);
    await beforeWrite?.call();
    saved.add(event.pass);
  }
}

void main() {
  testWidgets(
    'a failed head retries in order without waiting for another song',
    (tester) async {
      final first = Completer<void>();
      final store = _Store();
      final history = ListeningHistory()..connect(store);
      try {
        store.beforeWrite = () async {
          store.beforeWrite = null;
          await first.future;
          throw StateError('interrupted write');
        };
        history.record(_listen(1));
        await tester.pump();
        history.record(_listen(2));
        first.complete();
        await tester.pump();
        expect(store.attempts, [1]);
        await tester.pump(const Duration(seconds: 5));
        expect(store.saved, [1, 2]);
        expect(store.attempts, [1, 1, 2]);
      } finally {
        await history.close();
      }
    },
  );

  testWidgets(
    'a full backlog stops retrying a broken store and can drain again',
    (tester) async {
      final store = _Store()
        ..beforeWrite = () async => throw StateError('busy');
      final history = ListeningHistory()..connect(store);
      try {
        for (var i = 0; i < 256; i++) {
          history.record(_listen(i));
        }
        await tester.pump();
        await tester.pump(const Duration(minutes: 1));
        final attempts = store.attempts.length;
        await tester.pump(const Duration(minutes: 10));
        expect(store.attempts, hasLength(attempts));
        store.beforeWrite = null;
        history.record(_listen(256));
        await tester.pump();
        expect(store.saved, List.generate(256, (index) => index));
        history.record(_listen(257));
        await tester.pump();
        expect(store.saved.last, 257);
      } finally {
        await history.close();
      }
    },
  );

  testWidgets('reconnect and shutdown retire delayed history writes', (
    tester,
  ) async {
    final old = _Store()..beforeWrite = () async => throw StateError('gone');
    final current = _Store();
    final history = ListeningHistory()..connect(old);
    history.record(_listen(1));
    await tester.pump();
    history.connect(current);
    await tester.pump();
    expect(current.saved, [1]);
    current.beforeWrite = () async => throw StateError('busy');
    history.record(_listen(2));
    await tester.pump();
    current.beforeWrite = null;
    await history.close();
    expect(current.saved, [1, 2]);
    history.record(_listen(3));
    await tester.pump(const Duration(minutes: 1));
    expect(current.attempts, [1, 2, 2]);
    expect(old.attempts, [1]);
  });
}
