import 'dart:async';

import 'package:cedarflake_shizuku/app/presentation/interface_locale.dart';
import 'package:cedarflake_shizuku/app/presentation/shizuku_app.dart';
import 'package:cedarflake_shizuku/app/window/window_controller.dart';
import 'package:cedarflake_shizuku/app/window/player_window.dart';
import 'package:cedarflake_shizuku/features/library/application/library_controller.dart';
import 'package:cedarflake_shizuku/features/library/application/library_gateway.dart';
import 'package:cedarflake_shizuku/features/library/application/song_file_reader.dart';
import 'package:cedarflake_shizuku/features/library/domain/library_snapshot.dart';
import 'package:cedarflake_shizuku/features/playback/application/listening_controller.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_backend.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_controller.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_session.dart';
import 'package:cedarflake_shizuku/features/playback/domain/listening_details.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_state.dart';
import 'package:cedarflake_shizuku/features/settings/application/appearance_controller.dart';
import 'package:cedarflake_shizuku/features/settings/presentation/appearance_scope.dart';
import 'package:flutter/widgets.dart' show Widget;
import 'package:flutter_test/flutter_test.dart';

import 'fake_playback_backend.dart';
import 'fake_window_backend.dart';

Future<PlaybackController> pumpPlayer(
  WidgetTester tester,
  FakePlaybackBackend? backend, {
  PlayerWindow? playerWindow,
  AppearanceController? appearance,
  bool nativeRegions = false,
  Future<PlaybackBackend> Function()? factory,
  PendingDetailsReader? detailsReader,
  ReadSongFile? readSongFile,
  int trackCount = 20,
  LibrarySnapshot? catalog,
  LibraryGateway? gateway,
}) async {
  final library = LibraryController(
    () async => gateway ?? PlayerCatalog(trackCount, catalog),
  );
  final playback = PlaybackController(factory ?? () async => backend!);
  final session = PlaybackSession(playback);
  final window = WindowController(FakeWindowBackend());
  final listening = detailsReader == null
      ? null
      : ListeningController(playback, detailsReader, _Offsets());
  addTearDown(() async {
    detailsReader?.completePending();
    await listening?.retire();
    listening?.dispose();
    await session.retire();
    session.dispose();
    playback.dispose();
    await library.retire();
    library.dispose();
    await window.retire();
    window.dispose();
  });
  await library.initialize();
  final locale = appearance == null ? null : InterfaceLocale(appearance);
  if (locale != null) addTearDown(locale.dispose);
  Widget app = ShizukuApp(
    window: window,
    locale: locale,
    library: library,
    session: session,
    listening: listening,
    explorer: (_, {required select}) async => false,
    readSongFile: readSongFile ?? (_) async => null,
    nativeRegions: nativeRegions,
    selectFolder: () async => null,
  );
  if (appearance != null) {
    app = AppearanceScope(notifier: appearance, child: app);
  }
  await tester.pumpWidget(
    playerWindow == null
        ? app
        : PlayerWindowScope(notifier: playerWindow, child: app),
  );
  await finishTransitions(tester);
  return playback;
}

class PlayerCatalog implements LibraryGateway {
  PlayerCatalog(this.trackCount, this.catalog);
  final LibrarySnapshot? catalog;
  final int trackCount;

  @override
  Future<int?> reviewIssues() async => null;
  @override
  Future<void> retryTrack(int id) async {}
  @override
  Future<int> retryScanIssues(SourceSummary source, {String? path}) async => 0;

  @override
  Future<ScanIssuePage> scanIssues(int sourceId, {int page = 0}) async =>
      const ScanIssuePage.empty();

  @override
  Stream<void> get changes => const Stream.empty();
  @override
  Future<LibrarySnapshot> snapshot() async =>
      catalog ??
      LibrarySnapshot(
        tracks: List.generate(
          trackCount,
          (id) => TrackSummary(
            id: id,
            sourceId: 1,
            path: 'track-$id.flac',
            title: '星の航路 — 長い原曲名が途中で切れても操作できる $id',
            artist: 'Shizuku Fixture',
          ),
        ),
      );
  @override
  Future<void> importFolder(String path) async {}
  @override
  Future<void> removeSource(int sourceId) async {}
  @override
  Future<void> stop() async {}
  @override
  Future<void> close() async {}
}

Future<void> finishTransitions(WidgetTester tester) async {
  // Playback keeps a continuous wave ticker after finite UI transitions finish.
  await tester.pump();
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

Future<void> finishPlayback(
  WidgetTester tester,
  PlaybackController playback,
) async {
  for (var step = 0; step < 40; step++) {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump(const Duration(milliseconds: 25));
    if (playback.snapshot.phase != PlaybackPhase.loading) break;
  }
  await finishTransitions(tester);
  expect(playback.snapshot.phase, isNot(PlaybackPhase.loading));
}

class PendingDetailsReader implements ListeningDetailsReader {
  final requests = <String, Completer<ListeningDetails>>{};
  @override
  Future<ListeningDetails> read(PlaybackTrack track) =>
      (requests[track.path] = Completer<ListeningDetails>()).future;

  void completePending() {
    for (final request in requests.values) {
      if (!request.isCompleted) request.complete(const ListeningDetails());
    }
  }
}

class _Offsets implements LyricOffsetStore {
  @override
  Duration read(String path) => Duration.zero;
  @override
  bool save(String path, Duration offset) => true;
}
