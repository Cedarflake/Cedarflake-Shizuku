import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../playback/application/timing/wave_sync_controller.dart';
import 'settings_section.dart';
import 'wave_sync_dialog.dart';

class WaveSyncSetting extends StatelessWidget {
  const WaveSyncSetting({
    required this.sync,
    required this.showDeviceName,
    super.key,
  });

  final WaveSyncController sync;
  final bool showDeviceName;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final strings = AppLocalizations.of(context);
    final device = sync.output;
    return SettingsRow(
      icon: Symbols.graphic_eq_rounded,
      title: strings.waveSync,
      subtitle: Text(
        showDeviceName
            ? device?.name ?? strings.waveNoOutput
            : strings.waveSyncByDevice,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: device == null
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  sync.delayMs == 0
                      ? strings.waveNoDelay
                      : strings.waveDelay(sync.delayMs),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 12),
                const Icon(Symbols.chevron_right_rounded),
              ],
            ),
      enabled: device != null,
      onTap: device == null ? null : () => showWaveSyncDialog(context, sync),
    );
  }
}
