import 'dart:async';

import 'package:cedarflake_shizuku/features/library/application/library_activity.dart';
import 'package:cedarflake_shizuku/features/library/application/browsing/library_browser.dart';
import 'package:cedarflake_shizuku/features/library/application/library_controller.dart';
import 'package:cedarflake_shizuku/features/library/application/library_failure.dart';
import 'package:cedarflake_shizuku/features/library/application/ports/library_gateway.dart';
import 'package:cedarflake_shizuku/features/library/domain/library_browse.dart';
import 'package:cedarflake_shizuku/features/library/domain/library_snapshot.dart';
import 'package:cedarflake_shizuku/features/library/domain/personal_library.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/playlist_fixture.dart';

void main() {
  test('the playing favorite waits for the initial catalog snapshot', () async {
    final store = PlaylistCatalogFixture();
    final library = LibraryController(() async => store);
    addTearDown(() async {
      await library.retire();
      library.dispose();
    });
    var checked = false;
    library.addListener(() {
      if (!library.loading || store.reads == 0) return;
      checked = true;
      expect(
        library.collections.favoriteForSong(null, 'song.wav', null).change,
        isNull,
      );
    });
    await library.initialize();
    expect(checked, isTrue);
    await library.collections.favoriteForSong(null, 'song.wav', null).change!();
    expect(store.changesRequested.single, isA<FavoriteFile>());
  });

  test(
    'automatic track retry cannot consume a pending playlist result',
    () async {
      final store = PlaylistCatalogFixture();
      final library = LibraryController(
        () async => store,
        files: PlaylistFilesFixture(),
      );
      addTearDown(() async {
        await library.retire();
        library.dispose();
      });
      await library.initialize();
      final importing = library.importPlaylist();
      await Future<void>.delayed(Duration.zero);
      Future<TrackSummary?>? retry;
      void retryWhenReady() {
        if (!library.canMutate) return;
        library.removeListener(retryWhenReady);
        retry = library.retryTrack(42);
      }

      library.addListener(retryWhenReady);
      store.imports.single.complete((
        playlistId: 8,
        added: 1,
        unavailable: 0,
        skipped: 0,
        duplicates: 0,
      ));
      await importing;
      expect(retry, isNotNull);
      await retry;
      expect((library.takeNotice() as PlaylistImported).result.playlistId, 8);
      expect(library.takeNotice(), isNull);
    },
  );

  test(
    'a cancelled choice or a late file after retirement never starts an import',
    () async {
      final store = PlaylistCatalogFixture();
      final files = PlaylistFilesFixture()..prompt = Completer<String?>();
      final library = LibraryController(() async => store, files: files);
      addTearDown(library.dispose);
      await library.initialize();
      final first = library.importPlaylist();
      await library.importPlaylist();
      expect(files.choices, 1);
      expect(library.progress, isNull);
      files.prompt!.complete(null);
      await first;
      expect(library.canImportPlaylist, isTrue);
      files.prompt = Completer<String?>();
      final second = library.importPlaylist();
      await library.retire();
      files.prompt!.complete('late.m3u8');
      await second;
      expect(store.imports, isEmpty);
      expect(library.canImportPlaylist, isFalse);
    },
  );

  test(
    'a late stop response cannot settle a subsequent playlist import',
    () async {
      final store = PlaylistCatalogFixture()..stopping = Completer<void>();
      final library = LibraryController(
        () async => store,
        files: PlaylistFilesFixture(),
      );
      addTearDown(() async {
        await library.retire();
        library.dispose();
      });
      await library.initialize();
      final first = library.importPlaylist();
      await Future<void>.delayed(Duration.zero);
      final stop = library.stop();
      store.imports.first.completeError(LibraryFailure.stopped);
      await first;
      final second = library.importPlaylist();
      await Future<void>.delayed(Duration.zero);
      expect(store.imports, hasLength(2));
      store.stopping!.completeError(LibraryFailure.unavailable);
      await stop;
      expect(library.canMutate, isFalse);
      expect(library.takeNotice(), isNull);
      store.imports.last.completeError(LibraryFailure.inspection);
      await second;
      expect(library.canImportPlaylist, isTrue);
      expect(library.takeNotice(), isA<PlaylistImportFailed>());
      expect(library.takeNotice(), isNull);
    },
  );

  test('revisiting albums respects sorting and a refreshed catalog', () async {
    TrackSummary song(int id, String album, int number) => TrackSummary(
      id: id,
      sourceId: 1,
      path: 'C:/Music/$id.flac',
      title: 'Track $id',
      album: album,
      trackNumber: number,
    );
    final gateway = _Gateway()
      ..onSnapshot = () async => LibrarySnapshot(
        tracks: [song(1, 'A', 2), song(2, 'A', 1), song(3, 'B', 1)],
      );
    final controller = LibraryController(() async => gateway);
    await controller.initialize();
    final browser = LibraryBrowser(controller, null);
    addTearDown(() async {
      browser.dispose();
      await controller.retire();
      controller.dispose();
    });

    browser.selectTab(LibrarySection.albums);
    Iterable<int> recordIds() => browser
        .albumTracks(browser.albumShelf.first.key)
        .map((track) => track.id);
    expect(recordIds(), [2, 1]);
    browser.open(browser.results.groups.first);
    browser.changeAlbum(browser.albumShelf.last);
    expect(browser.results.songs.single.id, 3);
    expect(browser.path, hasLength(1));
    browser.changeAlbum(browser.albumShelf.first);
    expect(browser.results.songs.map((t) => t.id), [2, 1]);
    browser.reorder((order: TrackOrder.sequence, descending: true));
    expect(browser.results.songs.map((t) => t.id), [1, 2]);
    expect(browser.albumShelf.map((g) => g.title), ['B', 'A']);
    browser.backTo(0);
    expect(browser.results.groups.map((g) => g.title), ['B', 'A']);
    browser.open(browser.results.groups.last);
    expect(browser.results.songs.map((t) => t.id), [1, 2]);
    browser.backTo(0);

    browser.navigate(BrowseDestination.home);
    gateway.onSnapshot = () async =>
        LibrarySnapshot(tracks: [song(1, 'C', 1), song(4, 'A', 1)]);
    await controller.refresh();
    browser.navigate(BrowseDestination.library);
    expect(browser.results.groups.map((g) => g.title), ['C', 'A']);
    browser.open(browser.results.groups.last);
    expect(browser.results.songs.single.id, 4);
    browser.filterSearch(type: LibrarySection.albums, currentOnly: false);
    browser.search('A');
    expect(browser.albumShelf.single.title, 'A');
    browser.open(browser.albumShelf.single);
    expect(browser.results.songs.single.id, 4);
    browser.reorder((order: TrackOrder.sequence, descending: false));
    expect(browser.albumShelf.single.title, 'A');
    browser.resetSearch();
    expect(browser.albumShelf.map((g) => g.title), ['A', 'C']);
    expect(recordIds(), [4]);
  });

  test('history refresh reuses albums until the catalog changes', () async {
    final tracks = _collection(2, firstId: 1).tracks;
    final gateway = _Gateway()
      ..onSnapshot = () async => LibrarySnapshot(tracks: tracks);
    final controller = LibraryController(() async => gateway);
    addTearDown(() async {
      await controller.retire();
      controller.dispose();
    });
    await controller.initialize();
    final original = controller.lists;
    final albums = original.newestAlbums;
    expect(original.recent, isEmpty);
    expect(controller.trackById(1), tracks.first);

    gateway.onSnapshot = () async => LibrarySnapshot(
      tracks: tracks,
      history: const {1: (lastPlayed: 100, plays: 1)},
    );
    await controller.refresh();
    expect(controller.lists.recent, [tracks.first]);
    expect(original.recent, isEmpty);
    expect(controller.lists.newestAlbums, same(albums));

    gateway.onSnapshot = () async => _collection(1, firstId: 3);
    await controller.refresh();
    expect(controller.trackById(1), isNull);
    expect(controller.lists.newestAlbums.single.count, 1);
    expect(controller.lists.added.single.id, 3);
  });

  test('a stale refresh cannot replace the latest collection', () async {
    final gateway = _Gateway();
    final controller = LibraryController(() async => gateway);
    addTearDown(() async {
      await controller.retire();
      controller.dispose();
    });
    await controller.initialize();
    final pending = Completer<LibrarySnapshot>();
    gateway.onSnapshot = () => pending.future;
    final older = controller.refresh();
    gateway.onSnapshot = () async => _collection(301, firstId: 1000);
    await controller.refresh();
    pending.complete(_collection(200));
    await older;
    expect(controller.snapshot.tracks, hasLength(301));
    expect(controller.snapshot.tracks.first.id, 1000);
  });

  test(
    'failed refresh preserves the collection until retry succeeds',
    () async {
      final gateway = _Gateway()..onSnapshot = () async => _collection(201);
      final controller = LibraryController(() async => gateway);
      addTearDown(() async {
        await controller.retire();
        controller.dispose();
      });
      await controller.initialize();
      gateway.snapshotFailure = StateError('Read failed');
      await controller.refresh();
      expect(controller.failure, LibraryFailure.storage);
      expect(controller.snapshot.tracks, hasLength(201));
      gateway.snapshotFailure = null;
      gateway.onSnapshot = () async => _collection(302);
      await controller.retry();
      expect(controller.failure, isNull);
      expect(controller.snapshot.tracks, hasLength(302));
    },
  );

  test('catalog ownership failure remains specific and can retry', () async {
    var attempts = 0;
    final gateway = _Gateway();
    final controller = LibraryController(() async {
      if (attempts++ == 0) throw LibraryFailure.inUse;
      return gateway;
    });
    addTearDown(() async {
      await controller.retire();
      controller.dispose();
    });
    await controller.initialize();
    expect(controller.failure, LibraryFailure.inUse);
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
      expect(controller.failure, LibraryFailure.storage);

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

LibrarySnapshot _collection(int count, {int firstId = 0}) => LibrarySnapshot(
  tracks: List.generate(
    count,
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
  Future<int?> reviewIssues() async => null;
  @override
  Future<void> retryTrack(int id) async {}
  @override
  Future<int> retryScanIssues(SourceSummary source, {String? path}) async => 0;

  @override
  Future<ScanIssuePage> scanIssues(int sourceId, {int page = 0}) async =>
      const ScanIssuePage.empty();

  _Gateway({this.onClose});

  final Future<void> Function()? onClose;
  Object? snapshotFailure;
  final events = StreamController<void>.broadcast(sync: true);
  Future<LibrarySnapshot> Function()? onSnapshot;
  int snapshotCalls = 0;
  int closeCalls = 0;

  @override
  Stream<void> get changes => events.stream;

  @override
  Future<LibrarySnapshot> snapshot() async {
    snapshotCalls++;
    if (snapshotFailure case final error?) throw error;
    return await onSnapshot?.call() ?? const LibrarySnapshot();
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
