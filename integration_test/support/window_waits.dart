import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart' as desktop;

Future<void> waitForWindow(
  WidgetTester tester,
  bool Function() condition,
) async {
  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (!condition() && DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 20));
  }
  expect(
    condition(),
    isTrue,
    reason: 'The native window state did not settle.',
  );
}

Future<void> waitForWindowSize(
  WidgetTester tester,
  desktop.Window window,
  Size target,
) async {
  bool matches() {
    final actual = window.size.toSize();
    return (actual.width - target.width).abs() <= 1 &&
        (actual.height - target.height).abs() <= 1;
  }

  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (!matches() && DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 20));
  }
  expect(
    matches(),
    isTrue,
    reason: 'The native window did not resize to $target.',
  );
}
