import 'dart:io';

import 'package:mpv_audio_kit/mpv_audio_kit.dart' as mpv;

import '../../application/ports/wave_output.dart';
import 'windows_wave_output.dart';

OutputDeviceSource desktopOutputDevices() =>
    Platform.isWindows ? const WindowsWaveOutput() : const _MpvDevices();

/// The unbound client observes mpv's native device identifiers even while
/// playback is paused or has not been opened. It never loads media.
class _MpvDevices implements OutputDeviceSource {
  const _MpvDevices();

  @override
  Stream<OutputDevices> watchDevices() async* {
    mpv.MpvAudioKit.ensureInitialized();
    final monitor = mpv.Player(
      configuration: const mpv.PlayerConfiguration(
        autoPlay: false,
        initialVolume: 0,
        resumePlayback: false,
      ),
    );
    try {
      await monitor.initialized;
      yield _ports(monitor.state.output.audioDevices);
      yield* monitor.stream.audioDevices.map(_ports);
    } finally {
      await monitor.dispose();
    }
  }

  static OutputDevices _ports(List<mpv.Device> items) {
    final seen = <String>{'auto', ''};
    return (
      // mpv's auto route is not a persistent hardware identifier.
      defaultId: null,
      devices: [
        for (final port in items)
          if (seen.add(port.name))
            (
              id: port.name,
              name: port.description.isEmpty ? port.name : port.description,
              isBluetoothHeadset: false,
            ),
      ],
    );
  }
}
