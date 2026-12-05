import 'dart:io';

import 'package:cedarflake_shizuku/features/playback/adapters/native_volume_preference_store.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_controller.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_volume.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nativeapi/nativeapi.dart' show Preferences;

import '../../support/fake_playback_backend.dart';

void main() {
  test('native volume survives restart, including mute and its restore level', () async {
    final scope =
        'Cedarflake.Shizuku.Tests.Volume.$pid.${DateTime.now().microsecondsSinceEpoch}';
    final preferences = Preferences.createWithScope(scope);
    if (preferences == null) fail('Could not open the test preferences.');
    final controllers = <PlaybackController>[];
    PlaybackController create(FakePlaybackBackend backend) {
      final controller = PlaybackController(
        () async => backend,
        volumeStore: NativeVolumePreferenceStore(scope: scope),
      );
      controllers.add(controller);
      return controller;
    }

    try {
      final first = create(FakePlaybackBackend());
      expect(first.snapshot.volume, 0.7);
      await first.setVolume(0.26);
      await first.retire();

      final backend = FakePlaybackBackend();
      backend.onOpen = () async => expect(backend.volumes, [0.26]);
      final second = create(backend);
      expect(second.snapshot.volume, 0.26);
      await second.playTrack(
        const PlaybackTrack(path: 'track.flac', title: 'Track'),
      );
      await second.toggleMute();
      await second.retire();

      final third = create(FakePlaybackBackend());
      expect(third.snapshot.volume, 0);
      await third.toggleMute();
      expect(third.snapshot.volume, 0.26);
      await third.retire();

      for (final corrupt in [
        'invalid',
        '{"level":-1,"unmutedLevel":0.2}',
        '{"level":1e400,"unmutedLevel":0.2}',
        '{"level":0,"unmutedLevel":0}',
      ]) {
        expect(preferences.set('playbackVolume', corrupt), isTrue);
        expect(NativeVolumePreferenceStore(scope: scope).load(), isNull);
      }
    } finally {
      for (final controller in controllers) {
        await controller.retire();
        controller.dispose();
      }
      try {
        expect(preferences.clear(), isTrue);
      } finally {
        preferences.dispose();
      }
    }
  }, skip: !Platform.isWindows);

  testWidgets('volume writes coalesce and a rejected write can retry on exit', (
    tester,
  ) async {
    final store = _Store();
    final controller = PlaybackController(
      () async => FakePlaybackBackend(),
      volumeStore: store,
    );
    try {
      await controller.setVolume(0.2);
      await controller.setVolume(0.4);
      await controller.setVolume(0.6);
      expect(store.saved, isEmpty);
      await tester.pump(const Duration(milliseconds: 250));
      expect(store.saved, [(level: 0.6, unmutedLevel: 0.6)]);

      store.accept = false;
      await controller.setVolume(0.3);
      await tester.pump(const Duration(milliseconds: 250));
      expect(tester.takeException(), isA<StateError>());
      expect(controller.snapshot.volume, 0.3);
      expect(controller.snapshot.failure, isNull);
      store.accept = true;
      await controller.setVolume(0.3);
      await controller.retire();
      expect(store.saved.last, (level: 0.3, unmutedLevel: 0.3));
      expect(store.saved, hasLength(2));
      await tester.pump(const Duration(seconds: 1));
      expect(store.saved, hasLength(2));
    } finally {
      await controller.retire();
      controller.dispose();
    }
  });
}

class _Store implements VolumePreferenceStore {
  final saved = <SavedPlaybackVolume>[];
  bool accept = true;
  @override
  SavedPlaybackVolume? load() => null;
  @override
  bool save(SavedPlaybackVolume value) {
    if (!accept) return false;
    saved.add(value);
    return true;
  }
}
