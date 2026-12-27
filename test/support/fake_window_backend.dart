import 'dart:async';

import 'package:cedarflake_shizuku/app/window/player_window.dart';
import 'package:cedarflake_shizuku/app/window/window_controller.dart';

class FakeWindowBackend implements WindowBackend {
  final changes = StreamController<bool>.broadcast(sync: true);
  final closes = StreamController<void>.broadcast(sync: true);
  final operations = <String>[];
  bool maximized = false;
  int disposalCount = 0;
  bool rejectClose = false;

  @override
  bool get isMaximized => maximized;
  @override
  Stream<bool> get maximizedChanges => changes.stream;
  @override
  Stream<void> get closeRequests => closes.stream;
  @override
  void minimize() => operations.add('minimize');
  @override
  void maximize() {
    operations.add('maximize');
    maximized = true;
    changes.add(true);
  }

  @override
  void restore() {
    operations.add('restore');
    maximized = false;
    changes.add(false);
  }

  @override
  void close() {
    operations.add('close');
    if (rejectClose) throw StateError('Native close was rejected.');
  }

  @override
  Future<void> dispose() async {
    disposalCount++;
    operations.add('dispose');
    await changes.close();
    await closes.close();
  }
}

class FakePlayerWindowHost implements PlayerWindowHost {
  PlayerForm form = PlayerForm.regular;
  bool pinned = false;

  @override
  void changeForm(PlayerForm form, {required bool pinned}) {
    this.form = form;
    this.pinned = form == PlayerForm.mini && pinned;
  }

  @override
  void pinMini(bool pinned) => this.pinned = pinned;
}
