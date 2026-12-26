import 'dart:async';

import 'package:cedarflake_shizuku/features/playback/adapters/desktop/windows_wave_output.dart';
import 'package:cedarflake_shizuku/features/playback/application/audio/playback_output.dart';
import 'package:cedarflake_shizuku/features/playback/application/ports/wave_output.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const local = (id: 'local', name: 'Output', isBluetoothHeadset: false);
  const remote = (
    id: '{0.0.0.00000000}.{headset}',
    name: 'Output',
    isBluetoothHeadset: true,
  );
  const speakers = (defaultId: 'local', devices: [local]);
  const both = (defaultId: 'local', devices: [local, remote]);

  test(
    'saved output returns after fallback without moving calibration',
    () async {
      final source = _Ports();
      final output = PlaybackOutput(source, preferredId: remote.id);
      addTearDown(source.events.close);
      addTearDown(output.dispose);

      source.events.add(speakers);
      await output.ready;
      expect(output.selectedId, isNull);
      expect(output.preferredId, remote.id);
      final changes = output.watch().toList();

      source.events.add(both);
      expect(output.current, remote);
      expect(
        WindowsWaveOutput.audioDeviceName(output.selectedId),
        'wasapi/{headset}',
      );
      source.events.add((defaultId: remote.id, devices: [local, remote]));
      source.events.add(speakers);
      expect(output.preferredId, remote.id);
      expect(WindowsWaveOutput.audioDeviceName(output.selectedId), 'auto');
      source.events.add(both);
      expect(output.selectedId, remote.id);
      output.select(null);
      source.events.add(speakers);
      source.events.add(both);
      expect(output.selectedId, isNull);
      expect(output.current, local);
      await output.retire();
      expect(source.events.hasListener, isFalse);
      expect(await changes, [local, remote, local, remote, local]);
    },
  );

  test(
    'a failed first reading does not block playback or later discovery',
    () async {
      final source = _Ports();
      final output = PlaybackOutput(source);
      addTearDown(source.events.close);
      addTearDown(output.dispose);
      source.events.addError(StateError('unavailable'));
      await output.ready;
      expect(output.current, isNull);
      source.events.add(both);
      expect(output.current, local);
      output.select(remote.id);
      expect(await output.watch().first, remote);
      await output.retire();
    },
  );
}

class _Ports implements OutputDeviceSource {
  final events = StreamController<OutputDevices>(sync: true);

  @override
  Stream<OutputDevices> watchDevices() => events.stream;
}
