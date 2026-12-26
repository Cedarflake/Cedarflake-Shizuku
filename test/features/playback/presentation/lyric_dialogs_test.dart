import 'package:cedarflake_shizuku/features/playback/domain/listening_details.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_state.dart';
import 'package:cedarflake_shizuku/features/playback/presentation/pages/now_playing_page.dart';
import 'package:cedarflake_shizuku/features/playback/presentation/widgets/track_artwork.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/fake_playback_backend.dart';
import '../../../support/player_fixture.dart';

void main() {
  testWidgets('lyric dialogs and mouse double taps preserve player controls', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final reader = PendingDetailsReader();
    final backend = FakePlaybackBackend();
    final playback = await pumpPlayer(tester, backend, detailsReader: reader);
    await tester.tap(find.byKey(const ValueKey('track-0')));
    await finishPlayback(tester, playback);
    reader.requests['track-0.flac']!.complete(
      const ListeningDetails(
        lyrics: '[00:00.00]First line\n[00:02.00]Second line',
      ),
    );
    await finishTransitions(tester);
    await tester.tap(find.byKey(const ValueKey('now-playing-entry')));
    await finishTransitions(tester);
    await tester.tap(find.byKey(const ValueKey('lyrics-offset')));
    await finishTransitions(tester);
    expect(find.byType(Dialog).hitTestable(), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await finishTransitions(tester);
    expect(find.byType(Dialog), findsNothing);
    expect(
      find.byKey(const ValueKey('now-playing-back')).hitTestable(),
      findsOneWidget,
    );
    expect(
      tester
          .widget<TextButton>(find.byKey(const ValueKey('lyrics-offset')))
          .focusNode
          ?.hasFocus,
      isTrue,
    );
    final lyrics = tester.getRect(find.byKey(const ValueKey('lyrics-focus')));
    final cover = find.descendant(
      of: find.byType(NowPlayingPage),
      matching: find.byType(TrackArtwork),
    );
    final blank = Offset(lyrics.right - 150, tester.getCenter(cover).dy);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    for (var tap = 0; tap < 2; tap++) {
      await mouse.down(blank);
      await tester.pump(const Duration(milliseconds: 16));
      await mouse.up();
      await tester.pump(const Duration(milliseconds: 80));
    }
    await finishPlayback(tester, playback);
    expect(backend.seeks, isNotEmpty);
    await mouse.down(
      tester.getCenter(find.byKey(const ValueKey('play-pause'))),
    );
    await mouse.up();
    await finishTransitions(tester);
    expect(playback.snapshot.phase, PlaybackPhase.paused);
    await mouse.removePointer();
    await tester.tap(find.byKey(const ValueKey('open-queue')));
    await finishTransitions(tester);
    await tester.tap(find.byKey(const ValueKey('lyrics-offset')));
    await finishTransitions(tester);
    tester.view.physicalSize = const Size(720, 560);
    await finishTransitions(tester);
    expect(FocusScope.of(tester.element(find.byType(Dialog))).hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await finishTransitions(tester);
    expect(find.byType(Dialog), findsNothing);
    expect(
      FocusScope.of(tester.element(find.byKey(const ValueKey('close-queue'))))
          .hasFocus,
      isTrue,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await finishTransitions(tester);
    expect(find.byKey(const ValueKey('close-queue')), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await finishTransitions(tester);
    expect(find.byKey(const ValueKey('now-playing-back')), findsNothing);
    expect(find.byKey(const ValueKey('track-0')).hitTestable(), findsOneWidget);
    expect(backend.opened, hasLength(1));
    expect(tester.takeException(), isNull);
  });
}
