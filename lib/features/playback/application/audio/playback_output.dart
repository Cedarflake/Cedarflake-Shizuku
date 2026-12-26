import 'dart:async';

import 'package:flutter/foundation.dart';

import '../ports/wave_output.dart';

/// The preferred device survives a disconnect. Playback and calibration follow
/// the active output, even while the saved device is unavailable.
final class PlaybackOutput extends ChangeNotifier implements WaveOutputSource {
  PlaybackOutput(OutputDeviceSource source, {this._preferredId}) {
    try {
      _subscription = source.watchDevices().listen(
        _update,
        onError: (Object _) => _update(_empty),
        onDone: _initialized,
      );
    } catch (_) {
      _initialized();
    }
  }

  static const OutputDevices _empty = (defaultId: null, devices: []);
  final _initial = Completer<void>();
  final _changes = StreamController<WaveOutput?>.broadcast();
  StreamSubscription<OutputDevices>? _subscription;
  OutputDevices _ports = _empty;
  String? _preferredId;
  Future<void>? _retirement;

  // Platform stream setup can fail without delivering an event. Allow
  // automatic routing in that case and still accept a later first reading.
  late final Future<void> ready = _initial.future.timeout(
    const Duration(seconds: 2),
    onTimeout: () {},
  );

  List<WaveOutput> get devices => _ports.devices;
  String? get preferredId => _preferredId;
  String? get selectedId => _ports.find(_preferredId)?.id;
  WaveOutput? get current =>
      _ports.find(_preferredId) ?? _ports.find(_ports.defaultId);

  void select(String? id) {
    if (_retirement != null || _preferredId == id) return;
    _preferredId = id;
    _publish();
  }

  void _initialized() {
    if (!_initial.isCompleted) _initial.complete();
  }

  void _update(OutputDevices next) {
    if (_retirement != null) return;
    if (_initial.isCompleted &&
        _ports.defaultId == next.defaultId &&
        listEquals(_ports.devices, next.devices)) {
      return;
    }
    _initialized();
    _ports = (
      defaultId: next.defaultId,
      devices: List<WaveOutput>.unmodifiable(next.devices),
    );
    _publish();
  }

  void _publish() {
    _changes.add(current);
    notifyListeners();
  }

  @override
  Stream<WaveOutput?> watch() => Stream<WaveOutput?>.multi((listener) {
    if (_retirement != null) {
      listener.close();
      return;
    }
    final subscription = _changes.stream.listen(
      listener.add,
      onDone: listener.close,
    );
    listener.onCancel = subscription.cancel;
    listener.add(current);
  }).distinct();

  Future<void> retire() => _retirement ??= _close();

  Future<void> _close() async {
    _initialized();
    try {
      await _subscription?.cancel();
    } finally {
      _subscription = null;
      await _changes.close();
      // Cancellation is one-shot. Propagate its error to current callers,
      // but a later shutdown attempt has no subscription left to cancel.
      _retirement = Future.value();
    }
  }

  @override
  void dispose() {
    unawaited(retire());
    super.dispose();
  }
}
