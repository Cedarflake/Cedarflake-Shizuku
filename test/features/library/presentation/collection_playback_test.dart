import 'dart:async';

import 'package:cedarflake_shizuku/app/presentation/explorer_actions.dart';
import 'package:cedarflake_shizuku/app/presentation/shizuku_app.dart';
import 'package:cedarflake_shizuku/features/library/domain/library_snapshot.dart';
import 'package:cedarflake_shizuku/features/playback/application/ports/playback_backend.dart';
import 'package:cedarflake_shizuku/l10n/app_localizations.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../../support/desktop_semantics_binding.dart';
import '../../../support/fake_playback_backend.dart';
import '../../../support/player_fixture.dart';

void main() {
  DesktopSemanticsBinding();

  testWidgets(
    'a genre rejects a second start during opening and replays its edited order at EOF',
    (tester) async {
      final ready = Completer<void>();
      final outputs = <FakePlaybackBackend>[];
      final player = await pumpPlayer(
        tester,
        null,
        catalog: const LibrarySnapshot(
          tracks: [
            TrackSummary(
              id: 1,
              sourceId: 1,
              path: 'a.wav',
              title: 'A',
              genre: 'Jazz',
            ),
            TrackSummary(
              id: 2,
              sourceId: 1,
              path: 'b.wav',
              title: 'B',
              genre: 'Jazz',
            ),
            TrackSummary(
              id: 3,
              sourceId: 1,
              path: 'c.wav',
              title: 'C',
              genre: 'Rock',
              missing: true,
            ),
          ],
        ),
        factory: () async {
          final output = FakePlaybackBackend();
          if (outputs.isEmpty) output.onOpen = () => ready.future;
          outputs.add(output);
          return output;
        },
      );
      final session = tester
          .widget<ShizukuApp>(find.byType(ShizukuApp))
          .session!;
      final play = find.byKey(const ValueKey('collection-play'));
      final button = find.descendant(
        of: play,
        matching: find.byType(FilledButton),
      );
      final back = find.byKey(const ValueKey('collection-back'));
      await tester.tap(find.byKey(const ValueKey('library-genres-tab')));
      await finishTransitions(tester);
      await tester.tap(find.text('Rock').hitTestable());
      await finishTransitions(tester);
      expect(tester.widget<FilledButton>(button).onPressed, isNull);
      await tester.tap(back);
      await finishTransitions(tester);
      await tester.tap(find.text('Jazz').hitTestable());
      await finishTransitions(tester);
      expect(outputs, isEmpty);
      try {
        await tester.tap(play);
        await tester.tap(play);
        await finishTransitions(tester);
        expect(tester.widget<FilledButton>(button).onPressed, isNull);
        expect(outputs, hasLength(1));
      } finally {
        ready.complete();
      }
      await finishPlayback(tester, player);
      session.reorder(1, 0);
      final original = session.snapshot.entries;
      expect(session.currentIndex, 1);
      outputs.single.events.add(const PlaybackUpdate(completed: true));
      await finishTransitions(tester);
      await tester.tap(play);
      await finishPlayback(tester, player);
      expect(session.snapshot.entries, same(original));
      expect(session.currentIndex, 0);
      expect(player.snapshot.track?.id, 2);
      expect(player.snapshot.playWhenReady, isTrue);
    },
  );

  testWidgets(
    'folder playback, album order and search each build the displayed collection',
    (tester) async {
      final root = p.absolute('Music');
      final catalog = LibrarySnapshot(
        sources: [
          SourceSummary(id: 1, path: root, state: SourceScanState.complete),
        ],
        tracks: [
          TrackSummary(
            id: 1,
            sourceId: 1,
            path: p.join(root, 'A.flac'),
            title: 'Air',
            artist: 'Mina',
            album: 'North',
            trackNumber: 2,
          ),
          TrackSummary(
            id: 2,
            sourceId: 1,
            path: p.join(root, 'CD', 'B.flac'),
            title: 'Bird',
            artist: 'Mina',
            album: 'North',
            trackNumber: 1,
          ),
          TrackSummary(
            id: 3,
            sourceId: 1,
            path: p.join(root, 'C.flac'),
            title: 'Cold',
            artist: 'Ren',
            album: 'North',
            trackNumber: 1,
          ),
          TrackSummary(
            id: 4,
            sourceId: 1,
            path: p.join(root, 'D.flac'),
            title: 'Dusk',
            artist: 'Mina',
            album: 'North',
            missing: true,
          ),
        ],
      );
      tester.view.physicalSize = const Size(1087, 747);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final playback = await pumpPlayer(
        tester,
        FakePlaybackBackend(),
        catalog: catalog,
      );
      final session = tester
          .widget<ShizukuApp>(find.byType(ShizukuApp))
          .session!;
      Iterable<int?> ids() => session.snapshot.entries.map((e) => e.track.id);
      Future<void> tap(Finder target) async {
        await tester.ensureVisible(target);
        await tester.tap(target);
        await finishPlayback(tester, playback);
      }

      Finder byKey(String key) => find.byKey(ValueKey(key));
      final field = find.byType(EditableText);
      Future<void> filter(String choice) async {
        await tap(byKey('library-search-menu'));
        await tap(byKey('search-$choice'));
      }

      final folders = byKey('library-folders-tab');
      await tester.tapAt(tester.getTopRight(folders) + const Offset(-3, 6));
      await finishTransitions(tester);
      expect(byKey('track-1').hitTestable(), findsOneWidget);
      await tap(folders);
      await tester.enterText(field, 'iR');
      await finishTransitions(tester);
      await filter('all');
      expect(byKey('track-1'), findsOneWidget);
      await filter('current');
      expect(byKey('track-1'), findsOneWidget);
      expect(byKey('track-2'), findsOneWidget);
      await tester.enterText(field, 'North');
      await finishTransitions(tester);
      expect(byKey('track-1'), findsNothing);
      await filter('albums');
      await tap(find.text('North').first);
      await tap(byKey('settings'));
      await tap(byKey('library-destination'));
      expect(tester.widget<EditableText>(field).controller.text, isEmpty);
      await tap(byKey('source-1'));
      final subfolders = byKey('collection-subfolders');
      expect(subfolders, findsOneWidget);
      expect(find.text('CD'), findsNothing);
      expect(byKey('track-2'), findsNothing);
      await tap(byKey('track-3'));
      expect(ids(), [1, 3]);
      expect(playback.snapshot.track!.id, 3);
      final s = AppLocalizations.of(tester.element(byKey('track-3')));
      final append = find.byTooltip(s.addToQueue).hitTestable();
      await tap(append);
      expect(ids(), [1, 3, 1, 2, 3]);
      expect(session.currentIndex, 1);
      final position = tester.getTopLeft(byKey('track-3'));
      await tap(byKey('track-choice-3'));
      expect(byKey('library-folders-tab').hitTestable(), findsOneWidget);
      expect(tester.getTopLeft(byKey('track-3')), position);
      await tap(append);
      expect(ids(), [1, 3, 1, 2, 3, 3]);
      expect(session.currentIndex, 1);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await finishTransitions(tester);
      expect(tester.getTopLeft(byKey('track-3')), position);
      await tap(byKey('collection-play'));
      expect(playback.snapshot.playWhenReady, isFalse);
      expect(ids(), [1, 3, 1, 2, 3, 3]);
      await tap(byKey('collection-play'));
      expect(playback.snapshot.playWhenReady, isTrue);
      expect(session.currentIndex, 1);
      session.clear();
      await finishTransitions(tester);
      await tap(byKey('collection-play'));
      expect(ids(), [1, 2, 3]);
      await tap(byKey('collection-shuffle'));
      expect(ids(), unorderedEquals([1, 2, 3]));
      expect(session.snapshot.shuffle, isTrue);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: tester.getCenter(subfolders));
      await finishTransitions(tester);
      await tap(subfolders);
      final child = find.text('CD').hitTestable();
      await mouse.moveTo(tester.getCenter(child));
      await finishTransitions(tester);
      final open = find.byTooltip(s.openInFileManager).hitTestable();
      expect(open, findsOneWidget);
      await mouse.moveTo(tester.getCenter(open));
      await finishTransitions(tester);
      expect(
        tester.getSemantics(open).getSemanticsData().tooltip,
        s.openInFileManager,
      );
      await mouse.moveTo(tester.getCenter(child));
      await tester.pump();
      await tester.tap(child);
      await finishPlayback(tester, playback);
      await mouse.removePointer();
      expect(subfolders, findsNothing);
      expect(byKey('track-2'), findsOneWidget);
      await tap(byKey('collection-play'));
      expect(ids(), [2]);
      expect(session.snapshot.shuffle, isFalse);
      await tap(byKey('collection-back'));
      await tap(byKey('library-albums-tab'));
      expect(find.text('North'), findsNWidgets(2));
      await tap(find.text('North').first);
      final playAlbum = byKey('collection-play');
      await tester.tapAt(tester.getTopLeft(playAlbum) + const Offset(2, 2));
      await finishPlayback(tester, playback);
      expect(ids(), [2]);
      await tap(playAlbum);
      expect(ids(), [3, 1]);
      await tap(append);
      expect(ids(), [3, 1, 3, 1]);
      await tester.showKeyboard(field);
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: 'iR',
          composing: TextRange(start: 0, end: 2),
        ),
      );
      await finishTransitions(tester);
      expect(byKey('collection-back'), findsOneWidget);
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(text: 'iR'),
      );
      await finishTransitions(tester);
      await tap(byKey('track-2'));
      expect(ids(), [1, 2]);
      await tester.enterText(find.byType(EditableText), 'nothing matches');
      await finishTransitions(tester);
      expect(byKey('track-2'), findsNothing);
      expect(ids(), [1, 2]);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await finishTransitions(tester);
      expect(byKey('collection-back'), findsOneWidget);
      await tap(byKey('library-folders-tab'));
      expect(subfolders, findsOneWidget);
      await tap(byKey('library-locate'));
      expect(byKey('track-2').hitTestable(), findsOneWidget);
      expect(byKey('library-locate'), findsNothing);
      expect(ids(), [1, 2]);

      await tester.enterText(field, 'Cold');
      await finishTransitions(tester);
      expect(byKey('track-3'), findsOneWidget);
      await tap(byKey('favorites-destination'));
      await tap(byKey('library-destination'));
      expect(tester.widget<EditableText>(field).controller.text, isEmpty);
      expect(byKey('track-2'), findsOneWidget);
      await tap(byKey('library-albums-tab'));
      expect(byKey('track-1'), findsOneWidget);
      expect(byKey('track-3'), findsOneWidget);
      expect(byKey('track-2'), findsNothing);
      expect(byKey('collection-back'), findsOneWidget);
      await tap(byKey('library-folders-tab'));
      expect(tester.widget<EditableText>(field).controller.text, isEmpty);
      expect(byKey('track-2'), findsOneWidget);
      expect(byKey('track-3'), findsNothing);
      await tester.enterText(field, 'Cold');
      await finishTransitions(tester);
      expect(byKey('track-3'), findsOneWidget);
      await filter('current');
      expect(byKey('track-3'), findsNothing);
      await tester.enterText(field, 'ir');
      await finishTransitions(tester);
      expect(byKey('track-2'), findsOneWidget);
      expect(byKey('track-1'), findsNothing);
      await tester.enterText(field, 'nort');
      await finishTransitions(tester);
      expect(byKey('track-2'), findsNothing);
      final input = tester.widget<EditableText>(field);
      input.controller.selection = const TextSelection.collapsed(offset: 2);
      await filter('albums');
      expect(input.focusNode.hasFocus, isTrue);
      expect(
        input.controller.selection,
        const TextSelection.collapsed(offset: 2),
      );
      expect(find.text('North'), findsOneWidget);
      expect(byKey('track-2'), findsNothing);
      await tap(find.text('North'));
      expect(byKey('track-2'), findsOneWidget);
      await tap(byKey('collection-back'));
      await filter('all');
      expect(find.text('North'), findsNWidgets(2));
      await tap(find.text('North').first);
      final first = byKey('track-2').evaluate().isNotEmpty;
      await tap(byKey('next-album'));
      expect(byKey('track-2'), first ? findsNothing : findsOneWidget);
      expect(ids(), [1, 2]);
      await tap(byKey('collection-back'));
      expect(find.text('North'), findsNWidgets(2));
      await filter('songs');
      expect(byKey('track-3'), findsNothing);
      await tap(byKey('library-search-menu'));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await finishTransitions(tester);
      expect(tester.widget<EditableText>(field).controller.text, 'nort');
      await tester.showKeyboard(field);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await finishTransitions(tester);
      expect(byKey('track-2'), findsOneWidget);
      expect(byKey('track-3'), findsNothing);
      expect(ids(), [1, 2]);
      await tap(byKey('collection-back'));
      expect(subfolders, findsOneWidget);
      expect(byKey('track-3'), findsOneWidget);
      expect(playback.snapshot.track!.id, 2);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
}
