import 'dart:async';

import 'package:cedarflake_shizuku/app/window/window_controller.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_window_backend.dart';

void main() {
  test('close joins pending work and submits native close only once', () async {
    final backend = FakeWindowBackend();
    final pending = Completer<void>();
    final controller = WindowController(
      backend,
      beforeClose: () => pending.future,
    );
    controller.toggleMaximized();
    expect(controller.isMaximized, isTrue);
    controller.toggleMaximized();
    expect(controller.isMaximized, isFalse);
    final first = controller.requestClose();
    final duplicate = controller.requestClose();
    expect(identical(first, duplicate), isTrue);
    expect(controller.isClosing, isTrue);
    expect(backend.operations, ['maximize', 'restore']);
    pending.complete();
    await first;
    await controller.requestClose();
    controller.minimize();
    expect(controller.isClosing, isTrue);
    expect(backend.operations, ['maximize', 'restore', 'close', 'dispose']);
    expect(backend.disposalCount, 1);
    controller.dispose();
    await controller.retire();
    expect(backend.disposalCount, 1);
  });

  test(
    'failed shutdown keeps a recoverable window and permits retry',
    () async {
      final backend = FakeWindowBackend();
      var attempts = 0;
      final reports = <FlutterErrorDetails>[];
      final previousHandler = FlutterError.onError;
      FlutterError.onError = reports.add;
      addTearDown(() => FlutterError.onError = previousHandler);
      final controller = WindowController(
        backend,
        beforeClose: () async {
          if (attempts++ == 0) {
            throw StateError('Pending operation could not finish.');
          }
        },
      );
      await controller.requestClose();
      expect(controller.closeFailed, isTrue);
      expect(controller.isClosing, isFalse);
      expect(backend.operations, isEmpty);
      expect(reports, hasLength(1));
      await controller.requestClose();
      expect(controller.closeFailed, isFalse);
      expect(backend.operations, ['close', 'dispose']);
      controller.dispose();
    },
  );

  test(
    'rejected native close preserves window actions and system retry',
    () async {
      final backend = FakeWindowBackend()..rejectClose = true;
      final reports = <FlutterErrorDetails>[];
      final previousHandler = FlutterError.onError;
      FlutterError.onError = reports.add;
      addTearDown(() => FlutterError.onError = previousHandler);
      final controller = WindowController(backend);
      await controller.requestClose();
      expect(controller.closeFailed, isTrue);
      expect(controller.isClosing, isFalse);
      expect(backend.disposalCount, 0);
      expect(reports, hasLength(1));

      controller.toggleMaximized();
      expect(controller.isMaximized, isTrue);
      controller.toggleMaximized();
      expect(controller.isMaximized, isFalse);
      backend.rejectClose = false;
      backend.closes.add(null);
      expect(controller.isClosing, isTrue);
      await controller.requestClose();
      expect(controller.closeFailed, isFalse);
      expect(backend.operations, [
        'close',
        'maximize',
        'restore',
        'close',
        'dispose',
      ]);
      controller.dispose();
    },
  );

  test('disposing during shutdown prevents a late native close', () async {
    final backend = FakeWindowBackend();
    final pending = Completer<void>();
    final controller = WindowController(
      backend,
      beforeClose: () => pending.future,
    );
    final closing = controller.requestClose();
    controller.dispose();
    await controller.retire();
    pending.complete();
    await closing;
    controller.toggleMaximized();
    controller.minimize();
    expect(backend.operations, ['dispose']);
  });

  test('direct exit skips the close preference and joins retirement', () async {
    final backend = FakeWindowBackend();
    var retired = 0;
    final window = WindowController(
      backend,
      shouldExit: () async => false,
      beforeClose: () async {
        retired++;
      },
    );
    addTearDown(window.dispose);
    await window.requestClose();
    expect(backend.disposalCount, 0);
    await window.exit();
    expect(retired, 1);
    expect(backend.disposalCount, 1);
  });
}
