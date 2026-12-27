import 'package:flutter/widgets.dart';

import '../application/appearance_controller.dart';
import '../domain/appearance_preferences.dart';

extension AppAccentColor on AppAccent {
  Color? get seedColor => switch (this) {
    AppAccent.lilac => const Color(0xFF8060B3),
    AppAccent.rose => const Color(0xFFAE486E),
    AppAccent.sea => const Color(0xFF007B72),
    AppAccent.amber => const Color(0xFFA0631D),
    AppAccent.system => null,
  };
}

class AppearanceScope extends InheritedNotifier<AppearanceController> {
  const AppearanceScope({
    required super.notifier,
    required super.child,
    super.key,
  });

  static AppearanceController? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppearanceScope>()?.notifier;
}
