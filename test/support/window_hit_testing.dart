import 'package:flutter_test/flutter_test.dart';
import 'package:window_manager/window_manager.dart';

bool hitsDragRegion(WidgetTester tester, Offset position) {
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
