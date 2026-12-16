import 'dart:math' as math;

import 'package:mpv_audio_kit/mpv_audio_kit.dart' as mpv;

import '../application/playback_audio.dart';
import '../domain/equalizer.dart';
import 'windows_wave_output.dart';

mpv.Device playbackDevice(String? id) => id == null
    ? mpv.Device.auto
    : mpv.Device(name: WindowsWaveOutput.audioDeviceName(id), description: '');

/// The first stage anchors the pre-processing wave tap across EQ edits.
List<mpv.AudioEffect> playbackEffects(EqualizerProfile eq) => [
  const mpv.AformatEffect(),
  if (eq.enabled) ...[
    for (final (index, frequency) in EqualizerProfile.frequencies.indexed)
      mpv.EqualizerEffect(
        frequency: frequency.toDouble(),
        gain: eq.gains[index],
        // Integer bands can clip boosted samples before the limiter sees them.
        precision: mpv.EqualizerPrecision.f32,
        widthType: mpv.EqualizerWidthType.o,
      ),
    if (eq.clippingProtection)
      mpv.AlimiterEffect(
        levelIn: math.pow(10, eq.preamp / 20).toDouble(),
        level: false,
        latency: true,
        limit: .98,
      ),
  ],
];

class MpvAudioProcessing {
  MpvAudioProcessing(this.player);
  final mpv.Player player;
  PlaybackOptions? _applied;

  Future<void> apply(PlaybackOptions next) async {
    final old = _applied;
    if (old?.selectedId != next.selectedId) {
      await player.setAudioDevice(playbackDevice(next.selectedId));
    }
    if ((old?.preservePitch ?? true) != next.preservePitch) {
      await player.setPitchCorrection(next.preservePitch);
    }
    if ((old?.rate ?? 1) != next.rate) {
      await player.setRate(next.rate);
    }
    if ((old?.loudness ?? LoudnessMode.off) != next.loudness) {
      await player.setReplayGain(
        mpv.ReplayGainSettings(
          mode: switch (next.loudness) {
            LoudnessMode.track => mpv.ReplayGain.track,
            LoudnessMode.album => mpv.ReplayGain.album,
            _ => mpv.ReplayGain.no,
          },
        ),
      );
    }
    final eq = next.equalizer;
    if (old?.equalizer != eq) {
      // The packaged build has no lavfi volume stage. Put gain before the
      // limiter when enabled, otherwise use mpv's independent dB gain.
      double gain(EqualizerProfile? e) =>
          e != null && e.enabled && !e.clippingProtection ? e.preamp : 0;
      final from = gain(old?.equalizer);
      final to = gain(eq);
      if (to < from) await player.setVolumeGain(to);
      await player.setAudioEffects(playbackEffects(eq));
      if (to > from) await player.setVolumeGain(to);
    }
    _applied = next;
  }
}
