import 'package:cedarflake_shizuku/app/presentation/artwork_provider.dart';
import 'package:cedarflake_shizuku/features/playback/application/ports/playback_backend.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_controller.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_state.dart';
import 'package:cedarflake_shizuku/features/playback/presentation/pages/now_playing_page.dart';
import 'package:cedarflake_shizuku/features/playback/presentation/widgets/playback_lyrics.dart';
import 'package:cedarflake_shizuku/features/playback/presentation/widgets/track_artwork.dart';
import 'package:cedarflake_shizuku/l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/fake_playback_backend.dart';

void main() {
  testWidgets('adaptive queue retains artwork through motion and resizing', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final backends = <FakePlaybackBackend>[];
    final playback = PlaybackController(() async {
      final backend = FakePlaybackBackend();
      backends.add(backend);
      return backend;
    });
    final backFocus = FocusNode();
    final queueOpen = ValueNotifier(false);
    addTearDown(() async {
      await playback.retire();
      playback.dispose();
      backFocus.dispose();
      queueOpen.dispose();
    });
    final artwork = find.byType(TrackArtwork);
    await tester.runAsync(() async {
      await playback.playTrack(
        const PlaybackTrack(
          path: 'track.flac',
          title: 'Track',
          artworkPath: 'test/fixtures/audio_metadata/cover.png',
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: ValueListenableBuilder(
            valueListenable: queueOpen,
            builder: (context, open, _) => NowPlayingPage(
              controller: playback,
              onPlayFrom: (_) {},
              onBack: () {},
              backFocus: backFocus,
              nativeRegions: false,
              onCloseQueue: () => queueOpen.value = false,
              supportingPanel: open
                  ? const SizedBox(key: ValueKey('queue-panel'))
                  : null,
            ),
          ),
        ),
      );
      await precacheImage(
        TrackArtwork.coverProvider(
          artworkProvider(path: 'test/fixtures/audio_metadata/cover.png')!,
          520,
        ),
        tester.element(artwork),
      );
    });
    await tester.pump();
    final raster = find.descendant(
      of: artwork,
      matching: find.byType(RawImage),
    );
    expect(tester.widget<RawImage>(raster).image, isNotNull);
    for (final width in [1000.0, 1400.0]) {
      queueOpen.value = false;
      tester.view.physicalSize = Size(width, 760);
      await tester.pumpAndSettle();
      final initial = tester.getRect(artwork);
      for (var transition = 0; transition < 3; transition++) {
        queueOpen.value = !queueOpen.value;
        await tester.pump();
        for (var frame = 0; frame < 40; frame++) {
          await tester.pump(const Duration(milliseconds: 16));
          if (queueOpen.value) {
            final panel = tester.getRect(
              find.byKey(const ValueKey('queue-panel')),
            );
            final lyrics = tester.getRect(find.byType(PlaybackLyrics));
            expect(panel.top, lyrics.top);
            expect(panel.bottom, lyrics.bottom);
          }
          expect(
            tester.widget<RawImage>(raster).image,
            isNotNull,
            reason:
                'Artwork vanished at width $width, transition $transition, frame $frame',
          );
        }
        await tester.pumpAndSettle();
        if (queueOpen.value) {
          final panel = tester.getRect(
            find.byKey(const ValueKey('queue-panel')),
          );
          expect(panel.right, lessThanOrEqualTo(width));
          expect(panel.left, greaterThanOrEqualTo(0));
        }
      }
      if (width == 1000) {
        expect(tester.getRect(artwork), initial);
        await tester.tapAt(const Offset(30, 400));
        await tester.pumpAndSettle();
        expect(queueOpen.value, isFalse);
      } else {
        final panel = tester.getRect(find.byKey(const ValueKey('queue-panel')));
        expect(tester.getRect(artwork).center.dx, lessThan(initial.center.dx));
        expect(tester.getRect(artwork).right, lessThan(panel.left));
      }
      expect(tester.takeException(), isNull);
    }
    backends.single.events.add(
      const PlaybackUpdate(position: Duration(seconds: 13)),
    );
    await tester.pump();
    expect(
      tester.widget<PlaybackLyrics>(find.byType(PlaybackLyrics)).position,
      const Duration(seconds: 13),
    );
    await tester.runAsync(
      () => playback.playTrack(
        const PlaybackTrack(path: 'other.flac', title: 'Other track'),
      ),
    );
    await tester.pump();
    expect(find.text('Other track'), findsOneWidget);
    expect(
      tester.widget<PlaybackLyrics>(find.byType(PlaybackLyrics)).trackKey,
      'other.flac',
    );
    const longTitle =
        'A long title that previously pushed the artist and album below the cover column';
    const artist = 'A long artist credit with more than one musician';
    for (final title in [longTitle, 'Short title']) {
      final before = tester.getRect(artwork);
      await tester.runAsync(
        () => playback.playTrack(
          PlaybackTrack(
            path: '$title.flac',
            title: title,
            artist: artist,
            album: title == longTitle ? 'Album' : null,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      final middle = tester.getRect(artwork);
      final lyrics = find.byType(PlaybackLyrics);
      expect(
        tester.widget<PlaybackLyrics>(lyrics).lineAnchorY,
        closeTo(middle.center.dy - tester.getRect(lyrics).top, 0.01),
      );
      await tester.pump(const Duration(milliseconds: 300));
      final after = tester.getRect(artwork);
      if (title == longTitle) {
        final titleBounds = tester.getRect(find.text(title));
        final artistBounds = tester.getRect(find.text(artist));
        final albumBounds = tester.getRect(find.text('Album'));
        expect(artistBounds.top, greaterThanOrEqualTo(titleBounds.bottom));
        expect(albumBounds.top, greaterThanOrEqualTo(artistBounds.bottom));
        expect(
          albumBounds.bottom,
          lessThanOrEqualTo(tester.getRect(lyrics).bottom),
        );
        expect(find.text('Album').hitTestable(), findsOneWidget);
      }
      expect(middle.top, isNot(before.top));
      expect(middle.top, isNot(after.top));
      expect(tester.takeException(), isNull);
    }
    expect(tester.takeException(), isNull);
  });
}
