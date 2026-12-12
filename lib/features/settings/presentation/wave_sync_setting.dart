import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../playback/application/wave_sync_controller.dart';
import 'wave_sync_dialog.dart';

class WaveSyncSetting extends StatelessWidget {
  const WaveSyncSetting({required this.sync, super.key});

  final WaveSyncController sync;

  Future<void> _open(BuildContext context) async {
    final session = sync.begin();
    if (session == null) return;
    try {
      await showDialog<void>(
        context: context,
        builder: (_) =>
            WaveSyncDialog(session: session, save: () => sync.save(session)),
      );
    } finally {
      await sync.end(session);
      session.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final strings = AppLocalizations.of(context);
    final device = sync.output;
    return Card.filled(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: theme.colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        minLeadingWidth: 24,
        horizontalTitleGap: 20,
        leading: const Icon(Symbols.graphic_eq_rounded),
        title: Text(
          strings.waveSync,
          style: theme.textTheme.bodyLarge?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            device?.name ?? strings.waveNoOutput,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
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
        onTap: device == null ? null : () => _open(context),
      ),
    );
  }
}
