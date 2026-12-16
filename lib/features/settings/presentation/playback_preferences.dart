import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../playback/application/playback_audio.dart';
import '../../playback/application/playback_output.dart';
import '../../playback/application/wave_sync_controller.dart';
import 'equalizer.dart';
import 'settings_choice_button.dart';
import 'settings_section.dart';
import 'wave_sync_setting.dart';

class PlaybackPreferences extends StatelessWidget {
  const PlaybackPreferences({required this.audio, this.sync, super.key});

  final PlaybackAudio audio;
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
            title: s.preservePitch,
            subtitle: Text(s.preservePitchHelp),
            trailing: Switch(
              value: audio.preservePitch,
              onChanged: audio.setPreservePitch,
            ),
            onTap: () => audio.setPreservePitch(!audio.preservePitch),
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
          SettingsRow(
            key: const ValueKey('open-equalizer'),
            icon: Symbols.graphic_eq_rounded,
            title: s.r8Equalizer,
            subtitle: Text(s.equalizerHelp),
            trailing: const Icon(Symbols.chevron_right_rounded),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                allowSnapshotting: false,
                builder: (_) => EqualizerPage(
                  settings: audio.equalizer,
                  onChanged: audio.setEqualizer,
                  outputId: audio.outputId,
                ),
              ),
            ),
          ),
          if (sync case final controller?) WaveSyncSetting(sync: controller),
        ],
      );
    },
  );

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
