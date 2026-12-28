import 'dart:async';

import 'package:cedarflake_shizuku/app/desktop/taskbar_buttons.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('cedarflake_shizuku/taskbar');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  Future<void> click(int revision, int index) async {
    final response = await messenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(MethodCall('click', [revision, index])),
      null,
    );
    if (response != null) channel.codec.decodeEnvelope(response);
  }

  late TaskbarButtons toolbar;
  late List<TaskbarButton> buttons;
  late List<int> batches;
  late List<int> actions;
  late bool active;
  Future<void> Function()? submit;

  setUp(() {
    active = true;
    batches = [];
    actions = [];
    submit = null;
    messenger.setMockMethodCallHandler(channel, (call) async {
      final batch = call.arguments as List;
      final rows = batch[1] as List;
      if (rows.isNotEmpty) {
        batches.add(batch[0] as int);
        await submit?.call();
      }
      return null;
    });
    toolbar = TaskbarButtons(() => active);
    buttons = [
      for (var i = 0; i < 4; i++)
        (Uint8List(1), 'Button $i', i != 0, () async => actions.add(i)),
    ];
  });

  tearDown(() {
    toolbar.dispose();
    messenger.setMockMethodCallHandler(channel, null);
  });

  test(
    'Explorer can restore the cached batch after a failed submission',
    () async {
      submit = () async => throw PlatformException(code: 'toolbar');
      toolbar.update(buttons);
      await Future<void>.delayed(Duration.zero);
      final restored = batches.single;
      await click(restored, 1);
      expect(actions, [1]);

      submit = null;
      toolbar.update(buttons);
      await Future<void>.delayed(Duration.zero);
      toolbar.update(buttons);
      expect(batches, hasLength(2));
      await click(restored, 1);
      await click(batches.last, 2);
      expect(actions, [1, 2]);
    },
  );

  test(
    'late errors and clicks cannot act on a replacement queue entry',
    () async {
      final pending = Completer<void>();
      submit = () => pending.future;
      toolbar.update(buttons);
      final old = batches.single;
      submit = null;
      toolbar.update(buttons, force: true);
      pending.completeError(PlatformException(code: 'toolbar'));
      await Future<void>.delayed(Duration.zero);
      toolbar.update(buttons);
      expect(batches, hasLength(2));

      final current = batches.last;
      await click(old, 1);
      await click(current, 0);
      await click(current, 4);
      await click(current, 3);
      active = false;
      await click(current, 2);
      active = true;
      toolbar.dispose();
      await click(current, 1);
      expect(actions, [3]);
    },
  );
}
