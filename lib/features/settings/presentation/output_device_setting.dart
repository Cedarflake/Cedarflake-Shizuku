import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../playback/application/audio/playback_output.dart';
import 'settings_choice_button.dart';
import 'settings_section.dart';

class OutputDeviceSetting extends StatelessWidget {
  const OutputDeviceSetting({
    required this.output,
    required this.onChanged,
    super.key,
  });

  final PlaybackOutput output;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: output,
    builder: (context, _) {
      final s = AppLocalizations.of(context);
      final fallback = output.preferredId != null && output.selectedId == null;
      final description = switch (output.current) {
        null when output.devices.isNotEmpty => s.outputUnidentified,
        null => s.waveNoOutput,
        final current when fallback => s.outputFallback(current.name),
        final current when output.preferredId == null => current.name,
        _ => s.outputReconnect,
      };
      return SettingsRow(
        icon: Symbols.speaker_rounded,
        title: s.audioOutputDevice,
        subtitle: Text(
          description,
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
              if (fallback) output.preferredId!: s.outputDisconnected,
              for (final device in output.devices) device.id: device.name,
            },
            onSelected: (id) => onChanged(id.isEmpty ? null : id),
          ),
        ),
      );
    },
  );
}
