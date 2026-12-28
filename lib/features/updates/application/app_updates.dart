import 'dart:async';

import 'package:flutter/foundation.dart';

import '../domain/windows_release.dart';

enum UpdatePhase {
  idle,
  checking,
  current,
  available,
  downloading,
  ready,
  restarting,
  failed,
}

enum UpdateProblem { network, integrity, handoff, preferences, busy }

typedef UpdateStartup = ({
  WindowsBuild? build,
  bool automatic,
  DateTime? checked,
  String? lastVersion,
  bool? lastSuccess,
});

abstract interface class UpdateHost {
  Future<UpdateStartup> start();
  bool save(bool automatic, DateTime? checked);
  Future<WindowsUpdate?> check(WindowsBuild build);
  Future<void> download(WindowsUpdate update, void Function(double) progress);
  Future<void> prepare(WindowsUpdate update);
  Future<void> commit();
  void cancel();
  Future<void> dispose();
}

class UpdateIntegrity implements Exception {}

/// Discovery is independent of the library. Only an explicit restart asks
/// bootstrap to complete its normal, joined shutdown.
class AppUpdates extends ChangeNotifier {
  AppUpdates(this._host, {required this.exit, required this.canExit});

  final UpdateHost _host;
  final Future<void> Function() exit;
  final bool Function() canExit;
  WindowsBuild? build;
  WindowsUpdate? update;
  UpdatePhase phase = UpdatePhase.idle;
  UpdateProblem? problem;
  bool automatic = true;
  double progress = 0;
  String? lastVersion;
  bool? lastSuccess;
  DateTime? _checked;
  Timer? _timer;
  bool _closed = false;
  int _generation = 0;
  bool _automaticCheck = false;
  bool get suggestDownload => _automaticCheck && phase == UpdatePhase.available;
  bool _prepared = false;
  Future<void>? _commit;
  final _work = <Future<void>>{};

  Future<void> _track(Future<void> job) {
    _work.add(job);
    return job.whenComplete(() => _work.remove(job));
  }

  bool get direct => build?.direct ?? false;
  bool get busy =>
      phase == UpdatePhase.downloading ||
      phase == UpdatePhase.checking ||
      phase == UpdatePhase.restarting;

  Future<void> initialize() => _track(_initialize());

  Future<void> _initialize() async {
    try {
      final initial = await _host.start();
      if (_closed) return;
      build = initial.build;
      automatic = initial.automatic;
      lastSuccess = initial.lastSuccess;
      lastVersion = initial.lastVersion;
      _checked = initial.checked;
      _schedule();
      notifyListeners();
    } catch (_) {
      // A checkout or an unrecognized installation is never an update target.
    }
  }

  void _schedule() {
    _timer?.cancel();
    if (!automatic || !direct || _closed || update != null) return;
    const period = Duration(days: 1);
    final remaining = _checked?.add(period).difference(DateTime.now());
    _timer = Timer(
      remaining == null || remaining.isNegative || remaining > period
          ? const Duration(seconds: 8)
          : remaining,
      () => check(background: true),
    );
  }

  void setAutomatic(bool enabled) {
    if (_closed || !direct || enabled == automatic) return;
    if (!_host.save(enabled, _checked)) {
      problem = UpdateProblem.preferences;
    } else {
      automatic = enabled;
      if (problem == UpdateProblem.preferences) problem = null;
      if (!enabled && _automaticCheck && phase == UpdatePhase.checking) {
        cancel();
      }
      _schedule();
    }
    notifyListeners();
  }

  Future<void> check({bool background = false}) => _track(_check(background));

  Future<void> _check(bool background) async {
    if (_closed ||
        !direct ||
        busy ||
        phase == UpdatePhase.ready ||
        _work.length >= 2 ||
        (background && !automatic)) {
      return;
    }
    _timer?.cancel();
    final generation = ++_generation;
    _automaticCheck = background;
    update = null;
    problem = null;
    phase = UpdatePhase.checking;
    notifyListeners();
    try {
      final next = await _host.check(build!);
      if (generation != _generation) return;
      update = next;
      phase = next == null ? UpdatePhase.current : UpdatePhase.available;
    } catch (error) {
      if (generation != _generation) return;
      problem = error is UpdateIntegrity || error is FormatException
          ? UpdateProblem.integrity
          : UpdateProblem.network;
      phase = UpdatePhase.failed;
    }
    _checked = DateTime.now().toUtc();
    _host.save(automatic, _checked);
    _schedule();
    notifyListeners();
  }

  Future<void> download() => _track(_download());

  Future<void> _download() async {
    final release = update;
    if (_closed ||
        release == null ||
        busy ||
        phase == UpdatePhase.ready ||
        _work.length >= 2) {
      return;
    }
    final generation = ++_generation;
    phase = UpdatePhase.downloading;
    problem = null;
    progress = 0;
    notifyListeners();
    try {
      await _host.download(release, (value) {
        if (generation != _generation) return;
        progress = value;
        notifyListeners();
      });
      if (generation != _generation) return;
      phase = UpdatePhase.ready;
    } catch (error) {
      if (generation != _generation) return;
      problem = error is UpdateIntegrity
          ? UpdateProblem.integrity
          : UpdateProblem.network;
      phase = UpdatePhase.failed;
    }
    notifyListeners();
  }

  Future<void> restart() async {
    final release = update;
    if (_closed || phase != UpdatePhase.ready || release == null) return;
    if (!canExit()) {
      problem = UpdateProblem.busy;
      notifyListeners();
      return;
    }
    phase = UpdatePhase.restarting;
    problem = null;
    notifyListeners();
    try {
      await _track(_host.prepare(release));
      if (_closed) return;
      if (!canExit()) throw StateError('Playback host is busy');
      _prepared = true;
      await exit();
    } catch (error) {
      if (_closed) return;
      _prepared = false;
      problem = error is UpdateIntegrity
          ? UpdateProblem.integrity
          : UpdateProblem.handoff;
      phase = UpdatePhase.failed;
      notifyListeners();
    }
  }

  void cancel() {
    if (_closed ||
        (phase != UpdatePhase.downloading && phase != UpdatePhase.checking)) {
      return;
    }
    _generation++;
    _automaticCheck = false;
    _host.cancel();
    phase = update == null ? UpdatePhase.idle : UpdatePhase.available;
    _schedule();
    notifyListeners();
  }

  Future<void> retire() async {
    if (_closed) return;
    _closed = true;
    _generation++;
    _timer?.cancel();
    _host.cancel();
    try {
      await Future.wait(_work.toList());
    } catch (_) {
      /* The operation reports its own failure. */
    }
    await _host.dispose();
  }

  Future<void> commitRestart() {
    if (!_prepared) return Future.value();
    // The native close can fail after the helper accepted its one-use marker.
    return _commit ??= Future<void>.sync(_host.commit)
        .catchError((Object error, StackTrace stack) {
          _commit = null;
          Error.throwWithStackTrace(error, stack);
        });
  }

  @override
  void dispose() {
    unawaited(retire());
    super.dispose();
  }
}
