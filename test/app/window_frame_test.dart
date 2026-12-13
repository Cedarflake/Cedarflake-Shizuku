import 'package:cedarflake_shizuku/app/window/window_app_bar.dart';
import 'package:cedarflake_shizuku/app/window/window_controller.dart';
import 'package:cedarflake_shizuku/app/window/window_frame.dart';
import 'package:cedarflake_shizuku/l10n/app_localizations.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

import '../support/fake_window_backend.dart';

bool _hitsDragRegion(WidgetTester tester, Offset position) {
  final targets = tester
      .hitTestOnBinding(position)
      .path
      .map((entry) => entry.target)
      .toSet();
  return find
      .byType(DragToMoveArea)
      .evaluate()
      .any((element) => targets.contains(element.findRenderObject()));
}

void main() {
  testWidgets('caption gaps and titles drag while controls stay separate', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final backend = FakeWindowBackend();
    final controller = WindowController(backend);
    addTearDown(() async {
      await controller.retire();
      controller.dispose();
    });
    var backClicks = 0;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: WindowFrame(
          controller: controller,
          child: Column(
            children: [
              WindowAppBar(
                title: const Text('正在播放', key: ValueKey('caption-title')),
                leading: IconButton(
                  key: const ValueKey('caption-back'),
                  onPressed: () => backClicks++,
                  icon: const Icon(Symbols.arrow_back_rounded),
                ),
              ),
              const Expanded(child: SizedBox.expand()),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final back = tester.getRect(find.byKey(const ValueKey('caption-back')));
    expect(
      _hitsDragRegion(tester, back.topCenter - const Offset(0, 1)),
      isTrue,
    );
    expect(_hitsDragRegion(tester, back.topCenter), isFalse);
    expect(_hitsDragRegion(tester, const Offset(400, 12)), isTrue);
    expect(_hitsDragRegion(tester, const Offset(400, 40)), isTrue);
    expect(
      _hitsDragRegion(
        tester,
        tester.getCenter(find.byKey(const ValueKey('caption-title'))),
      ),
      isTrue,
    );
    expect(_hitsDragRegion(tester, const Offset(400, 4)), isTrue);
    expect(_hitsDragRegion(tester, const Offset(400, 100)), isFalse);
    for (final key in [
      'caption-back',
      'window-minimize',
      'window-maximize',
      'window-close',
    ]) {
      final button = find.byKey(ValueKey(key));
      expect(_hitsDragRegion(tester, tester.getCenter(button)), isFalse);
      if (key != 'caption-back') {
        expect(
          _hitsDragRegion(
            tester,
            tester.getTopLeft(button) + const Offset(24, 4),
          ),
          isFalse,
        );
      }
    }

    await tester.tap(find.byKey(const ValueKey('caption-back')));
    expect(backClicks, 1);
    await tester.tap(find.byKey(const ValueKey('window-minimize')));
    expect(backend.operations, ['minimize']);
    await tester.tap(find.byKey(const ValueKey('window-maximize')));
    await tester.pumpAndSettle();
    expect(controller.isMaximized, isTrue);
    expect(_hitsDragRegion(tester, const Offset(400, 4)), isTrue);
    await tester.tap(find.byKey(const ValueKey('window-maximize')));
    await tester.pumpAndSettle();
    expect(_hitsDragRegion(tester, const Offset(400, 4)), isTrue);
    expect(tester.takeException(), isNull);
  });
}
