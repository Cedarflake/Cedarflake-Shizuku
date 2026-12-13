import 'package:cedarflake_shizuku/app/presentation/shizuku_scroll_behavior.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'lazy layout preserves wheel distance and buttons interrupt motion',
    (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      var clicks = 0;
      await tester.pumpWidget(
        MaterialApp(
          scrollBehavior: const ShizukuScrollBehavior(),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 400,
                height: 400,
                child: ListView.builder(
                  controller: controller,
                  itemCount: 100,
                  itemBuilder: (context, index) => SizedBox(
                    height: (index % 7 + 1) * 40,
                    child: TextButton(
                      onPressed: () => clicks++,
                      child: Text('Item $index'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> wheel(double delta, {Duration? frame}) async {
        await tester.sendEventToBinding(
          PointerScrollEvent(
            kind: PointerDeviceKind.mouse,
            position: tester.getCenter(find.byType(ListView)),
            scrollDelta: Offset(0, delta),
          ),
        );
        await tester.pump(frame);
      }

      await wheel(1200);
      expect(controller.offset, 0);
      await tester.pump(const Duration(milliseconds: 30));
      expect(controller.offset, inExclusiveRange(0, 1200));
      await tester.pumpAndSettle();
      expect(controller.offset, closeTo(1200, .01));

      // A wheel packet on every frame must not stall the list until release.
      for (var i = 0; i < 10; i++) {
        final before = controller.offset;
        await wheel(20, frame: const Duration(milliseconds: 8));
        expect(controller.offset, greaterThan(before));
      }
      expect(controller.offset, lessThan(1400));
      await tester.pumpAndSettle();
      expect(controller.offset, closeTo(1400, .01));
      await wheel(200);
      await tester.pump(const Duration(milliseconds: 30));
      final reversingFrom = controller.offset;
      await wheel(-100);
      await tester.pumpAndSettle();
      expect(controller.offset, closeTo(reversingFrom - 100, .01));

      await wheel(300);
      await tester.pump(const Duration(milliseconds: 30));
      await tester.tap(find.byType(TextButton).hitTestable().first);
      final interruptedAt = controller.offset;
      await tester.pumpAndSettle();
      expect(clicks, 1);
      expect(controller.offset, interruptedAt);
      await tester.pumpWidget(const SizedBox.shrink());
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
}
