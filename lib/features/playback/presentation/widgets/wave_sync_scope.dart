import 'package:flutter/widgets.dart';

import '../../application/timing/wave_sync_controller.dart';

class WaveSyncScope extends InheritedNotifier<WaveSyncController> {
  const WaveSyncScope({
    required super.notifier,
    required super.child,
    super.key,
  });

  static WaveSyncController? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<WaveSyncScope>()?.notifier;
}
