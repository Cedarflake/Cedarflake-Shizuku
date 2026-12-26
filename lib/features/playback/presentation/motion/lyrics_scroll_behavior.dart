import 'package:flutter/gestures.dart';

import '../../../../app/presentation/shizuku_scroll_behavior.dart';

class LyricsScrollBehavior extends ShizukuScrollBehavior {
  const LyricsScrollBehavior() : super(showScrollbars: false);

  @override
  Set<PointerDeviceKind> get dragDevices => {
    ...super.dragDevices,
    PointerDeviceKind.mouse,
  };
}
