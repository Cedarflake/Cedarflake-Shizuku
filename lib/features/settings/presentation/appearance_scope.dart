import 'package:flutter/widgets.dart';

import '../application/appearance_controller.dart';

class AppearanceScope extends InheritedNotifier<AppearanceController> {
  const AppearanceScope({
    required super.notifier,
    required super.child,
    super.key,
  });

  static AppearanceController? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppearanceScope>()?.notifier;
}
