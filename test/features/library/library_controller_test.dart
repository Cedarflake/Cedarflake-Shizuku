import 'dart:async';

import 'package:cedarflake_shizuku/features/library/application/library_controller.dart';
import 'package:cedarflake_shizuku/features/library/application/library_gateway.dart';
import 'package:cedarflake_shizuku/features/library/domain/library_snapshot.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'load more shares requests and scan refresh rejects an older prefix',
    () async {
      final gateway = _Gateway();
      gateway.onSnapshot = (limit) async => _prefix(limit);
      final controller = LibraryController(() async => gateway);
      final pending = Completer<LibrarySnapshot>();
      addTearDown(() async {
        if (!pending.isCompleted) pending.complete(_prefix(200));
        await controller.retire();
        controller.dispose();
      });
      await controller.initialize();
      expect(controller.snapshot.tracks, hasLength(100));

      final requestedLimits = <int>[];
      gateway.onSnapshot = (limit) {
        requestedLimits.add(limit);
        if (requestedLimits.length == 1) return pending.future;
        return Future.value(_prefix(limit, firstId: 1000));
      };
      final settled = Completer<void>();
      controller.addListener(() {
        if (controller.snapshot.tracks.first.id == 1000 &&
            !settled.isCompleted) {
          settled.complete();
        }
      });
      final more = controller.loadMore();
      expect(identical(more, controller.loadMore()), isTrue);
      expect(requestedLimits, [200]);
      gateway.events.add(null);
      await settled.future;
      expect(requestedLimits, [200, 200]);
      expect(controller.snapshot.tracks, hasLength(200));

      pending.complete(_prefix(200));
      await more;
      expect(controller.snapshot.tracks.first.id, 1000);
      expect(
        controller.snapshot.tracks.map((track) => track.id).toSet(),
        hasLength(200),
      );
      await controller.loadMore();
      expect(requestedLimits, [200, 200, 300]);
      expect(controller.snapshot.tracks, hasLength(300));
      await controller.loadMore();
      expect(controller.snapshot.tracks, hasLength(301));
      final calls = gateway.snapshotCalls;
      await controller.loadMore();
      expect(gateway.snapshotCalls, calls);
    },
  );

  test(
    'failed loading preserves visible tracks and retries the requested limit',
    () async {
      final gateway = _Gateway();
      gateway.onSnapshot = (limit) async => _prefix(limit);
      final controller = LibraryController(() async => gateway);
      addTearDown(() async {
        await controller.retire();
        controller.dispose();
      });
      await controller.initialize();
      gateway.snapshotFailure = StateError('Read failed');
      await controller.loadMore();
      expect(controller.failure, 'storage');
      expect(controller.snapshot.tracks, hasLength(100));
      gateway.snapshotFailure = null;
      await controller.retry();
      expect(controller.failure, isNull);
      expect(controller.snapshot.tracks, hasLength(200));
    },
  );

  test('catalog ownership failure remains specific and can retry', () async {
    var attempts = 0;
    final gateway = _Gateway();
    final controller = LibraryController(() async {
      if (attempts++ == 0) throw const LibraryFailure('inUse');
      return gateway;
    });
    addTearDown(() async {
      await controller.retire();
      controller.dispose();
    });
    await controller.initialize();
    expect(controller.failure, 'inUse');
    expect(controller.isReady, isFalse);
    await controller.retry();
    expect(controller.failure, isNull);
    expect(controller.isReady, isTrue);
  });

  test(
    'initialize shares the pending open and retains the connected gateway',
    () async {
      final opened = Completer<LibraryGateway>();
      final gateway = _Gateway();
      var openCalls = 0;
      final controller = LibraryController(() {
        openCalls++;
        return opened.future;
      });
      addTearDown(() async {
        await controller.retire();
        controller.dispose();
      });

      final first = controller.initialize();
      final second = controller.initialize();
      expect(openCalls, 1);
      expect(controller.loading, isTrue);
      opened.complete(gateway);
      await Future.wait([first, second]);

      expect(controller.isReady, isTrue);
      expect(gateway.snapshotCalls, 1);
      await controller.initialize();
      expect(openCalls, 1);
      expect(gateway.snapshotCalls, 1);
      expect(gateway.closeCalls, 0);
    },
  );

  test(
    'retire during storage recovery never opens a replacement worker',
    () async {
      final closeStarted = Completer<void>();
      final closeCompleted = Completer<void>();
      final gateway = _Gateway(
        onClose: () {
          if (!closeStarted.isCompleted) closeStarted.complete();
          return closeCompleted.future;
        },
      );
      var openCalls = 0;
      final controller = LibraryController(() async {
        openCalls++;
        return gateway;
      });
      addTearDown(() async {
        if (!closeCompleted.isCompleted) closeCompleted.complete();
        await controller.retire();
        controller.dispose();
      });
      await controller.initialize();
      gateway.snapshotFailure = StateError('Catalog read failed');
      await controller.refresh();
      expect(controller.failure, 'storage');

      final recovery = controller.retry();
      await closeStarted.future;
      expect(controller.loading, isTrue);
      var retired = false;
      final retirement = controller.retire().then((_) => retired = true);
      expect(controller.isRetiring, isTrue);
      expect(retired, isFalse);
      closeCompleted.complete();
      await Future.wait([recovery, retirement]);

      expect(retired, isTrue);
      expect(openCalls, 1);
      expect(controller.isReady, isFalse);
      await controller.initialize();
      expect(openCalls, 1);
    },
  );

  test('failed retirement can retry closing the same gateway', () async {
    var attempts = 0;
    final gateway = _Gateway(
      onClose: () async {
        if (++attempts == 1) throw StateError('Close failed');
      },
    );
    var openCalls = 0;
    final controller = LibraryController(() async {
      openCalls++;
      return gateway;
    });
    addTearDown(() async {
      await controller.retire();
      controller.dispose();
    });
    await controller.initialize();

    await expectLater(controller.retire(), throwsStateError);
    expect(controller.isRetiring, isFalse);
    expect(gateway.closeCalls, 1);
    await controller.retire();

    expect(gateway.closeCalls, 2);
    expect(openCalls, 1);
    expect(controller.isRetiring, isTrue);
    expect(controller.isReady, isFalse);
  });
}

LibrarySnapshot _prefix(int limit, {int firstId = 0}) => LibrarySnapshot(
  total: 301,
  tracks: List.generate(
    limit.clamp(0, 301),
    (index) => TrackSummary(
      id: firstId + index,
      sourceId: 1,
      path: 'C:/Music/${firstId + index}.flac',
      title: '${firstId + index}',
    ),
  ),
);

class _Gateway implements LibraryGateway {
  @override
  Future<List<ScanIssue>> scanIssues(int sourceId) async => const [];

  @override
  Future<List<TrackSummary>> playbackTracks() async =>
      (await snapshot()).tracks;

  _Gateway({this.onClose});

  final Future<void> Function()? onClose;
  Object? snapshotFailure;
  final events = StreamController<void>.broadcast(sync: true);
  Future<LibrarySnapshot> Function(int)? onSnapshot;
  int snapshotCalls = 0;
  int closeCalls = 0;

  @override
  Stream<void> get changes => events.stream;

  @override
  Future<LibrarySnapshot> snapshot({int trackLimit = 100}) async {
    snapshotCalls++;
    if (snapshotFailure case final error?) throw error;
    return await onSnapshot?.call(trackLimit) ?? const LibrarySnapshot();
  }

  @override
  Future<void> importFolder(String path) async {}

  @override
  Future<void> removeSource(int sourceId) async {}

  @override
  Future<void> stop() async {}

  @override
  Future<void> close() async {
    closeCalls++;
    await onClose?.call();
    await events.close();
  }
}
