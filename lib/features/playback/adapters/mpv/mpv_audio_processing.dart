import 'dart:io';
import 'dart:math' as math;

import 'package:mpv_audio_kit/mpv_audio_kit.dart' as mpv;

import '../../application/audio/playback_audio.dart';
import '../../domain/equalizer.dart';
import '../../domain/equalizer_response.dart';
import '../desktop/windows_wave_output.dart';

mpv.Device playbackDevice(String? id) => id == null
    ? mpv.Device.auto
    : mpv.Device(
        name: Platform.isWindows ? WindowsWaveOutput.audioDeviceName(id) : id,
        description: '',
      );

mpv.ReplayGain replayGainMode(LoudnessMode mode) => switch (mode) {
  LoudnessMode.track => mpv.ReplayGain.track,
  LoudnessMode.album => mpv.ReplayGain.album,
  _ => mpv.ReplayGain.no,
};

/// The first stage anchors the pre-processing wave tap across EQ edits.
List<mpv.AudioEffect> playbackEffects(
  EqualizerProfile eq, {
  required int sampleRate,
  bool mixing = false,
}) {
  final scale = eq.enabled && eq.clippingProtection
      ? math.pow(10, eq.effectivePreamp(sampleRate) / 20).toDouble()
      : 1.0;
  final levelIn = math.max(scale, mpv.AlimiterEffect.levelInMin);
  return [
    const mpv.AformatEffect(),
    if (eq.enabled) ...[
      for (final (index, frequency) in EqualizerProfile.frequencies.indexed)
        if (frequency * 2 < sampleRate)
          mpv.EqualizerEffect(
            frequency: frequency.toDouble(),
            gain: eq.gains[index],
            // Integer bands can clip boosted samples before the limiter sees them.
            precision: mpv.EqualizerPrecision.f32,
            widthType: mpv.EqualizerWidthType.o,
          ),
    ],
    // Loud sources can add constructively even along an equal-power curve.
    // Protect the shared output once, after the mix and any EQ boosts.
    if (mixing || eq.enabled && eq.clippingProtection)
      mpv.AlimiterEffect(
        levelIn: levelIn,
        levelOut: scale / levelIn,
        level: false,
        latency: true,
        limit: .98,
      ),
  ];
}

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
    // Live PCM carries no file tags. Each decoder applies its own ReplayGain.
    if (!next.crossfade.enabled &&
        (old?.loudness ?? LoudnessMode.off) != next.loudness) {
      await player.setReplayGain(
        mpv.ReplayGainSettings(mode: replayGainMode(next.loudness)),
      );
    }
    final eq = next.equalizer;
    final previous = old?.equalizer;
    if (previous == null ||
        previous.enabled != eq.enabled ||
        eq.enabled &&
            (old?.sampleRate != next.sampleRate ||
                previous.gains != eq.gains ||
                previous.preamp != eq.preamp ||
                previous.autoPreamp != eq.autoPreamp ||
                previous.clippingProtection != eq.clippingProtection)) {
      // The packaged build has no lavfi volume stage. Put gain before the
      // limiter when enabled, otherwise use mpv's independent dB gain.
      double gain(PlaybackOptions? options) =>
          options != null && !options.equalizer.clippingProtection
          ? options.equalizer.effectivePreamp(options.sampleRate)
          : 0;
      final from = gain(old);
      final to = gain(next);
      if (to < from) await player.setVolumeGain(to);
      await player.setAudioEffects(
        playbackEffects(
          eq,
          sampleRate: next.sampleRate,
          mixing: next.crossfade.enabled,
        ),
      );
      if (to > from) await player.setVolumeGain(to);
    }
    _applied = next;
  }
}
