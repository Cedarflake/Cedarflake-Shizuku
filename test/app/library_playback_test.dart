import 'package:cedarflake_shizuku/app/presentation/app_browser.dart';
import 'package:cedarflake_shizuku/features/library/domain/library_snapshot.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_queue.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_playback_backend.dart';
import '../support/player_fixture.dart';

void main() {
  testWidgets(
    'play and enqueue resolve the same displayed occurrences after a catalog refresh',
    (tester) async {
      final catalog = PlayerCatalog(5, null);
      final backend = FakePlaybackBackend();
      final playback = await pumpPlayer(tester, backend, gateway: catalog);
      final browser = tester.widget<AppBrowser>(find.byType(AppBrowser));
      final session = browser.session!;
      final displayed = catalog.value.tracks;
      final selection = [
        displayed[1],
        displayed[2],
        displayed[0],
        displayed[3],
        displayed[4],
        displayed[1],
      ];
      const moved = TrackSummary(
        id: 1,
        sourceId: 1,
        path: 'new/location.flac',
        title: 'Moved',
      );
      catalog.value = LibrarySnapshot(
        tracks: [
          displayed[0],
          moved,
          const TrackSummary(
            id: 2,
            sourceId: 1,
            path: 'track-2.flac',
            title: 'Missing',
            missing: true,
          ),
          const TrackSummary(
            id: 3,
            sourceId: 1,
            path: 'track-3.flac',
            title: 'Unreadable',
            unplayable: true,
          ),
        ],
      );
      await browser.library.refresh();

      browser.playCollection!((
        tracks: selection,
        selected: displayed[1],
        shuffle: false,
        origin: null,
        source: null,
      ));
      await finishPlayback(tester, playback);
      final paths = [moved.path, displayed[0].path, moved.path];
      expect(session.snapshot.entries.map((e) => e.track.path), paths);
      final current = session.snapshot.currentId;
      const position = Duration(seconds: 11);
      final seek = playback.seek(position);
      await tester.pump();
      await seek;

      browser.enqueue!(selection, next: false);
      expect(session.snapshot.entries.map((e) => e.track.path), [
        ...paths,
        ...paths,
      ]);
      browser.enqueue!(selection, next: true);
      final entries = session.snapshot.entries;
      expect(entries.map((e) => e.track.path), [
        moved.path,
        ...paths,
        ...paths.skip(1),
        ...paths,
      ]);
      expect(entries.map((e) => e.id).toSet(), hasLength(9));
      browser.enqueue!(
        List.filled(QueueSnapshot.maxEntries, displayed[0]),
        next: false,
      );
      expect(session.snapshot.failure, QueueFailure.limit);
      expect(session.snapshot.entries, same(entries));
      expect(session.snapshot.currentId, current);
      expect(playback.snapshot.position, position);
      expect(backend.opened, [moved.path]);
      await finishTransitions(tester);
    },
  );
}
