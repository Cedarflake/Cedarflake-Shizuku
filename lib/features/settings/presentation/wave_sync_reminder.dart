import 'package:material_ui/material_ui.dart';

import '../../../app/presentation/app_notifications.dart';
import '../../../l10n/app_localizations.dart';
import '../../playback/presentation/widgets/wave_sync_scope.dart';
import 'wave_sync_dialog.dart';

class WaveSyncReminder extends StatefulWidget {
  const WaveSyncReminder({required this.child, super.key});

  final Widget child;

  @override
  State<WaveSyncReminder> createState() => _WaveSyncReminderState();
}

class _WaveSyncReminderState extends State<WaveSyncReminder> {
  String? _offered;
  AppNotice? _notice;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final sync = WaveSyncScope.of(context);
    final target = sync?.calibrationTarget;
    if (_offered == target) return;
    _notice?.close();
    _notice = null;
    _offered = null;
    if (sync == null ||
        target == null ||
        ModalRoute.isCurrentOf(context) == false) {
      return;
    }
    _offered = target;
    final strings = AppLocalizations.of(context);
    _notice = AppNotifications.of(context).show(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        persist: false,
        duration: const Duration(seconds: 6),
        hitTestBehavior: HitTestBehavior.deferToChild,
        content: Text(strings.waveBluetoothHint),
        action: SnackBarAction(
          label: strings.waveCalibrate,
          onPressed: () {
            if (mounted && sync.calibrationTarget == target) {
              showWaveSyncDialog(context, sync);
            }
          },
        ),
      ),
      kind: AppNoticeKind.suggestion,
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;

  @override
  void dispose() {
    _notice?.close();
    super.dispose();
  }
}
