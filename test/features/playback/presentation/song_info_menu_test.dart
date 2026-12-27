import 'dart:async';

import 'package:cedarflake_shizuku/app/presentation/shizuku_app.dart';
import 'package:cedarflake_shizuku/features/library/application/browsing/song_file_reader.dart';
import 'package:cedarflake_shizuku/features/library/domain/library_snapshot.dart';
import 'package:cedarflake_shizuku/features/playback/presentation/pages/now_playing_page.dart';
import 'package:cedarflake_shizuku/features/playback/presentation/widgets/track_artwork.dart';
import 'package:cedarflake_shizuku/l10n/app_localizations.dart';
import 'package:flutter/gestures.dart'
    show PointerDeviceKind, kSecondaryMouseButton;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/desktop_semantics_binding.dart';
import '../../../support/fake_playback_backend.dart';
import '../../../support/player_fixture.dart';

void main() {
  DesktopSemanticsBinding();

  testWidgets(
    'file details follow the selected row without changing playback',
    (tester) async {
      final backend = FakePlaybackBackend();
      final requests = <String>[];
      final pending = Completer<SongFileDetails?>();
      final player = await pumpPlayer(
        tester,
        backend,
        trackCount: 3,
        readSongFile: (path) async {
          requests.add(path);
          if (requests.length == 1) return pending.future;
          return const SongFileDetails(
            size: 2048,
            sampleRate: 48000,
            codec: 'flac',
          );
        },
      );
      final menu = find.byKey(const ValueKey('track-menu-1'));
      final labels = AppLocalizations.of(tester.element(menu));
      await tester.tap(menu);
      await finishTransitions(tester);
      expect(requests, isEmpty);
      await tester.tap(find.text(labels.songInformation));
      await finishTransitions(tester);
      expect(requests, ['track-1.flac']);
      expect(backend.opened, isEmpty);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await finishTransitions(tester);
      await tester.tap(find.byKey(const ValueKey('track-0')));
      await finishPlayback(tester, player);
      await tester.tap(find.byKey(const ValueKey('open-queue')));
      await finishTransitions(tester);
      final session = tester
          .widget<ShizukuApp>(find.byType(ShizukuApp))
          .session!;
      final id = session.snapshot.entries.last.id;
      await tester.tap(find.byKey(ValueKey('queue-menu-$id')));
      await finishTransitions(tester);
      await tester.tap(find.text(labels.songInformation));
      await finishTransitions(tester);
      pending.complete(const SongFileDetails(size: 100, sampleRate: 44100));
      await finishTransitions(tester);
      expect(requests, ['track-1.flac', 'track-2.flac']);
      expect(find.text('48000 Hz'), findsOneWidget);
      expect(find.text('44100 Hz'), findsNothing);
      expect(player.snapshot.track?.id, 0);
      expect(backend.opened, hasLength(1));
      expect(session.snapshot.entries, hasLength(3));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await finishTransitions(tester);
    },
  );

  testWidgets(
    'song menu dismisses before the player and copies only available tags',
    (tester) async {
      final copied = <String>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String);
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );

      const name = 'A long title that is truncated on screen · 交响曲「清晨」';
      const artist = 'Artist A, Artist B';
      const album = 'Volume 1';
      final playback = await pumpPlayer(
        tester,
        null,
        factory: () async => FakePlaybackBackend(),
        catalog: const LibrarySnapshot(
          tracks: [
            TrackSummary(
              id: 1,
              sourceId: 1,
              path: '1.flac',
              title: name,
              artist: artist,
              album: album,
            ),
            TrackSummary(id: 2, sourceId: 1, path: '2.flac', title: 'Untitled'),
          ],
        ),
      );
      await tester.tap(find.byKey(const ValueKey('track-1')));
      await finishPlayback(tester, playback);
      await tester.tap(find.byKey(const ValueKey('now-playing-entry')));
      await finishTransitions(tester);
      final title = find.byType(SelectionArea).hitTestable().first;
      final s = AppLocalizations.of(tester.element(title));
      Future<void> openMenu() async {
        await tester.tap(
          title,
          buttons: kSecondaryMouseButton,
          kind: PointerDeviceKind.mouse,
        );
        await finishTransitions(tester);
      }

      await openMenu();
      await tester.tap(find.text(s.songInformation));
      await finishTransitions(tester);
      expect(find.text(s.songFileUnavailable), findsOneWidget);
      expect(playback.snapshot.track?.id, 1);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await finishTransitions(tester);
      await openMenu();
      expect(find.text(s.copySongInfo), findsOneWidget);
      final cover = find.descendant(
        of: find.byType(NowPlayingPage),
        matching: find.byType(TrackArtwork),
      );
      await tester.tapAt(
        tester.getTopLeft(cover) + const Offset(18, 18),
        kind: PointerDeviceKind.mouse,
      );
      await finishTransitions(tester);
      expect(find.text(s.copySongInfo), findsNothing);
      expect(copied, isEmpty);

      final material = MaterialLocalizations.of(tester.element(title));
      final start = tester.getTopLeft(title) + const Offset(2, 12);
      final pointer = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await pointer.down(start);
      await pointer.moveTo(start + const Offset(110, 0));
      await pointer.up();
      await tester.pump();
      await tester.tapAt(
        start + const Offset(35, 0),
        buttons: kSecondaryMouseButton,
        kind: PointerDeviceKind.mouse,
      );
      await finishTransitions(tester);
      expect(find.text(material.selectAllButtonLabel), findsNothing);
      final copy = find.text(material.copyButtonLabel);
      await pointer.moveTo(tester.getCenter(copy));
      await tester.pump();
      await tester.tap(copy, kind: PointerDeviceKind.mouse);
      await finishTransitions(tester);
      await pointer.removePointer();
      expect(copied.single, isNotEmpty);
      expect(name, startsWith(copied.single));
      expect(copied.single, isNot(name));
      copied.clear();

      for (final label in [
        s.copySongInfo,
        s.copySongTitle,
        s.copyArtistName,
        s.copyAlbumName,
      ]) {
        await openMenu();
        await tester.tap(find.text(label));
        await finishTransitions(tester);
        expect(find.text(s.copySongInfo), findsNothing);
      }
      expect(copied, ['$name - $artist - $album', name, artist, album]);
      await openMenu();
      await tester.tap(find.byKey(const ValueKey('next-track')).hitTestable());
      await finishPlayback(tester, playback);
      expect(find.text(s.copySongInfo), findsNothing);
      await openMenu();
      expect(find.text(s.copyArtistName), findsNothing);
      expect(find.text(s.copyAlbumName), findsNothing);
      await tester.tap(find.text(s.copySongInfo));
      await finishTransitions(tester);
      expect(copied.last, 'Untitled');

      await openMenu();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await finishTransitions(tester);
      expect(find.text(s.copySongInfo), findsNothing);
      expect(title, findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await finishTransitions(tester);
      expect(find.byType(NowPlayingPage), findsNothing);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
}
