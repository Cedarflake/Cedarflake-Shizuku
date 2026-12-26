import 'package:cedarflake_shizuku/features/playback/application/playback_controller.dart';
import 'package:cedarflake_shizuku/features/playback/application/audio/playback_volume.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_playback_backend.dart';

void main() {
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
