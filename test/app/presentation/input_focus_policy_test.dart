import 'package:cedarflake_shizuku/app/presentation/input_focus_policy.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('unmount restores focus strategy and removes keyboard handler', (
    tester,
  ) async {
    final previous = FocusManager.instance.highlightStrategy;
    addTearDown(() => FocusManager.instance.highlightStrategy = previous);
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTraditional;
    await tester.pumpWidget(
      const InputFocusPolicy(
        child: SizedBox.expand(child: ColoredBox(color: Color(0xff000000))),
      ),
    );
    await tester.tapAt(const Offset(10, 10), kind: PointerDeviceKind.mouse);
    await tester.pump();
    expect(FocusManager.instance.highlightMode, FocusHighlightMode.touch);

    await tester.pumpWidget(const SizedBox.shrink());
    expect(
      FocusManager.instance.highlightStrategy,
      FocusHighlightStrategy.alwaysTraditional,
    );
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTouch;
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    expect(
      FocusManager.instance.highlightStrategy,
      FocusHighlightStrategy.alwaysTouch,
    );
  });
}
