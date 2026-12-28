import 'dart:async';

import 'package:cedarflake_shizuku/features/updates/application/app_updates.dart';
import 'package:cedarflake_shizuku/features/updates/domain/windows_release.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pub_semver/pub_semver.dart';

final _target = WindowsUpdate(
  WindowsBuild(
    Version.parse('0.1.0-alpha.3'),
    3,
    'a' * 40,
    9,
    Distribution.portable,
  ),
  UpdateAsset('package', 4, 'b' * 64),
);

class _Host implements UpdateHost {
  Distribution kind = Distribution.portable;
  bool enabled = true;
  DateTime? last;
  final events = <String>[];
  Completer<WindowsUpdate?>? wait;
  bool failDownload = false;
  bool rejectCommit = false;
  Completer<void>? preparing;

  @override
  Future<UpdateStartup> start() async => (
    build: WindowsBuild(Version.parse('0.1.0-alpha.2'), 2, 'b' * 40, 8, kind),
    checked: last,
    automatic: enabled,
    lastVersion: null,
    lastSuccess: null,
  );
  @override
  bool save(bool automatic, DateTime? checked) {
    enabled = automatic;
    last = checked;
    return true;
  }

  @override
  Future<WindowsUpdate?> check(WindowsBuild build) async {
    events.add('check');
    if (wait != null) return wait!.future;
    return _target;
  }

  @override
  Future<void> download(
    WindowsUpdate update,
    void Function(double) progress,
  ) async {
    events.add('download');
    progress(0.5);
    if (failDownload) throw UpdateIntegrity();
    progress(1);
  }

  @override
  Future<void> prepare(WindowsUpdate update) async {
    events.add('prepare');
    await preparing?.future;
  }

  @override
  Future<void> commit() async {
    events.add('commit');
    if (rejectCommit) throw StateError('Handoff failed');
  }

  @override
  void cancel() {}
  @override
  Future<void> dispose() async {
    events.add('dispose');
  }
}

void main() {
  late _Host host;
  late AppUpdates flow;
  var ready = true;
  setUp(() {
    ready = true;
    host = _Host();
    flow = AppUpdates(
      host,
      canExit: () => ready,
      exit: () async {
        await flow.retire();
        host.events.add('joined');
        await flow.commitRestart();
      },
    );
  });
  tearDown(() async {
    await flow.retire();
    flow.dispose();
  });

  test('closing during preparation retires the helper without committing an install', () async {
    await flow.initialize();
    await flow.check();
    await flow.download();
    host.preparing = Completer<void>();
    final restart = flow.restart();
    final shutdown = flow.retire();
    host.preparing!.complete();
    await Future.wait([restart, shutdown]);
    await flow.commitRestart();
    expect(host.events, ['check', 'download', 'prepare', 'dispose']);
  });

  for (final rejectFirst in [true, false]) {
    test(
      'retrying close only repeats a failed handoff (failure: $rejectFirst)',
      () async {
        await flow.initialize();
        await flow.check();
        await flow.download();
        host.rejectCommit = rejectFirst;
        await flow.restart();
        host.rejectCommit = false;
        await Future.wait([flow.commitRestart(), flow.commitRestart()]);
        await flow.commitRestart();
        expect(
          host.events.where((e) => e == 'commit'),
          hasLength(rejectFirst ? 2 : 1),
        );
      },
    );
  }

  testWidgets(
    'only discovery is automatic, restart waits for normal session shutdown',
    (tester) async {
      await flow.initialize();
      await tester.pump(const Duration(seconds: 7));
      expect(host.events, isEmpty);
      await tester.pump(const Duration(seconds: 2));
      expect(host.events, ['check']);
      expect(flow.suggestDownload, isTrue);
      await flow.download();
      expect(flow.phase, UpdatePhase.ready);
      ready = false;
      await flow.restart();
      expect(flow.problem, UpdateProblem.busy);
      expect(host.events, ['check', 'download']);
      ready = true;
      await flow.restart();
      expect(host.events, [
        'check',
        'download',
        'prepare',
        'dispose',
        'joined',
        'commit',
      ]);
    },
  );
  testWidgets('opt-out cancels discovery and a late response cannot prompt', (
    tester,
  ) async {
    host.wait = Completer();
    await flow.initialize();
    await tester.pump(const Duration(seconds: 9));
    flow.setAutomatic(false);
    host.wait!.complete(_target);
    await tester.pump(const Duration(days: 2));
    expect(flow.phase, UpdatePhase.idle);
    expect(host.enabled, isFalse);
    expect(host.events, ['check']);
    await flow.check();
    expect(flow.suggestDownload, isFalse);
    expect(flow.phase, UpdatePhase.available);
  });
  testWidgets(
    'the last check survives a restart and manual checks are independent',
    (tester) async {
      host.last = DateTime.now().toUtc();
      await flow.initialize();
      await tester.pump(const Duration(minutes: 1));
      expect(host.events, isEmpty);
      await flow.check();
      expect(host.events, ['check']);
    },
  );
  testWidgets('a packaged build leaves updates to the system', (tester) async {
    host.kind = Distribution.msix;
    await flow.initialize();
    await tester.pump(const Duration(days: 2));
    await flow.check();
    await flow.download();
    await flow.restart();
    expect(host.events, isEmpty);
  });
  test(
    'failed verification and ordinary shutdown cannot start the installer',
    () async {
      host.failDownload = true;
      await flow.initialize();
      await flow.check();
      await flow.download();
      await flow.restart();
      expect(flow.problem, UpdateProblem.integrity);
      await flow.retire();
      await flow.commitRestart();
      expect(host.events, ['check', 'download', 'dispose']);
    },
  );
  test(
    'retirement joins a cancelled request even after a duplicate check',
    () async {
      host.wait = Completer();
      await flow.initialize();
      final request = flow.check();
      await flow.check();
      final closed = flow.retire();
      await Future<void>.delayed(Duration.zero);
      expect(host.events, ['check']);
      host.wait!.complete(_target);
      await request;
      await closed;
      expect(host.events, ['check', 'dispose']);
      expect(flow.update, isNull);
    },
  );
}
