import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../playback/application/playback_audio.dart';
import '../../playback/application/playback_output.dart';
import '../../playback/application/wave_sync_controller.dart';
import '../../playback/domain/crossfade.dart';
import 'settings_choice_button.dart';
import 'settings_section.dart';
import 'wave_sync_setting.dart';

class PlaybackPreferences extends StatelessWidget {
  const PlaybackPreferences({
    required this.audio,
    required this.openEqualizer,
    this.sync,
    super.key,
  });

  final PlaybackAudio audio;
  final VoidCallback openEqualizer;
  final WaveSyncController? sync;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: audio,
    builder: (context, _) {
      final s = AppLocalizations.of(context);
      return SettingsSection(
        title: s.playbackSettings,
        children: [
          if (audio.output case final output?) _device(context, output),
          SettingsRow(
            icon: Symbols.speed_rounded,
            title: s.playbackPitch,
            subtitle: Text(
              audio.preservePitch ? s.preservePitchHelp : s.followRateHelp,
            ),
            trailing: SettingsChoiceButton<bool>(
              buttonKey: const ValueKey('playback-pitch'),
              label: s.playbackPitch,
              value: audio.preservePitch,
              labels: {true: s.preservePitch, false: s.followRate},
              onSelected: audio.setPreservePitch,
            ),
          ),
          SettingsRow(
            icon: Symbols.volume_up_rounded,
            title: s.loudnessMode,
            subtitle: Text(s.loudnessHelp),
            trailing: SettingsChoiceButton<LoudnessMode>(
              buttonKey: const ValueKey('loudness-mode'),
              label: s.loudnessMode,
              value: audio.loudness,
              labels: {
                LoudnessMode.off: s.loudnessOff,
                LoudnessMode.automatic: s.loudnessAuto,
                LoudnessMode.track: s.loudnessTrack,
                LoudnessMode.album: s.loudnessAlbum,
              },
              onSelected: audio.setLoudness,
            ),
          ),
          _crossfade(context),
          SettingsRow(
            key: const ValueKey('open-equalizer'),
            icon: Symbols.graphic_eq_rounded,
            title: s.r8Equalizer,
            subtitle: Text(s.equalizerHelp),
            trailing: const Icon(Symbols.chevron_right_rounded),
            onTap: openEqualizer,
          ),
          if (sync case final controller?) WaveSyncSetting(sync: controller),
        ],
      );
    },
  );

  Widget _crossfade(BuildContext context) {
    final s = AppLocalizations.of(context);
    final fade = audio.crossfade;
    final instant =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.reduceMotionOf(context);
    final duration = fade.enabled
        ? _fadeDuration(context, fade)
        : const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MergeSemantics(
          child: SettingsRow(
            icon: Symbols.join_inner_rounded,
            title: s.crossfadeTitle,
            subtitle: Text(s.crossfadeHelp),
            onTap: () => audio.setCrossfade(enabled: !fade.enabled),
            trailing: Switch(
              key: const ValueKey('crossfade-enabled'),
              value: fade.enabled,
              onChanged: (value) => audio.setCrossfade(enabled: value),
            ),
          ),
        ),
        if (instant)
          duration
        else
          AnimatedSize(
            alignment: AlignmentDirectional.topStart,
            duration: Durations.medium1,
            curve: Easing.standard,
            child: duration,
          ),
      ],
    );
  }

  Widget _fadeDuration(BuildContext context, Crossfade fade) {
    final s = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(60, 0, 24, 12),
      child: Row(
        children: [
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 16,
                thumbSize: const WidgetStateProperty<Size?>.fromMap({
                  WidgetState.pressed: Size(2, 32),
                  WidgetState.any: Size(4, 32),
                }),
              ),
              child: Semantics(
                label: s.crossfadeDuration,
                child: Slider(
                  key: const ValueKey('crossfade-duration'),
                  padding: const EdgeInsetsDirectional.only(end: 16),
                  min: Crossfade.minSeconds.toDouble(),
                  max: Crossfade.maxSeconds.toDouble(),
                  divisions: Crossfade.maxSeconds - Crossfade.minSeconds,
                  value: fade.seconds.toDouble(),
                  semanticFormatterCallback: (value) =>
                      s.collectionSeconds(value.round()),
                  onChanged: (value) =>
                      audio.setCrossfade(seconds: value.round()),
                ),
              ),
            ),
          ),
          SizedBox(
            width: MediaQuery.textScalerOf(context).scale(52),
            child: Text(
              s.collectionSeconds(fade.seconds),
              textAlign: TextAlign.end,
            ),
          ),
        ],
      ),
    );
  }

  Widget _device(BuildContext context, PlaybackOutput output) {
    final s = AppLocalizations.of(context);
    final fallback = output.preferredId != null && output.selectedId == null;
    return SettingsRow(
      icon: Symbols.speaker_rounded,
      title: s.audioOutputDevice,
      subtitle: Text(
        fallback ? s.outputFallback : output.current?.name ?? s.waveNoOutput,
        overflow: TextOverflow.ellipsis,
        maxLines: 2,
      ),
      trailing: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: (MediaQuery.sizeOf(context).width * .23).clamp(130, 280),
        ),
        child: SettingsChoiceButton<String>(
          buttonKey: const ValueKey('audio-output'),
          label: s.audioOutputDevice,
          value: output.preferredId ?? '',
          labels: {
            '': s.outputAutomatic,
            if (fallback) output.preferredId!: s.waveNoOutput,
            for (final device in output.devices) device.id: device.name,
          },
          onSelected: (id) => audio.selectOutput(id.isEmpty ? null : id),
        ),
      ),
    );
  }
}
