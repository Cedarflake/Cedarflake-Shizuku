import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/presentation/app_notifications.dart';
import '../../../l10n/app_localizations.dart';
import '../../updates/application/app_updates.dart';
import '../../updates/domain/windows_release.dart';
import 'settings_section.dart';

class UpdateScope extends InheritedNotifier<AppUpdates> {
  const UpdateScope({super.key, required super.notifier, required super.child});

  static AppUpdates? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<UpdateScope>()?.notifier;
}

String _status(AppUpdates updates, AppLocalizations strings) {
  final error = updates.problem;
  if (error != null) {
    return switch (error) {
      UpdateProblem.integrity => strings.updateInvalid,
      UpdateProblem.preferences => strings.updatePreferencesError,
      UpdateProblem.handoff => strings.updateHandoffError,
      UpdateProblem.network => strings.updateNetworkError,
      UpdateProblem.busy => strings.updateBusy,
    };
  }
  return switch (updates.phase) {
    UpdatePhase.checking => strings.updateChecking,
    UpdatePhase.available => strings.updateAvailable(
      updates.update!.target.version.toString(),
    ),
    UpdatePhase.downloading => strings.updateDownloading(
      (updates.progress * 100).floor(),
    ),
    UpdatePhase.ready => strings.updateReady(
      updates.update!.target.version.toString(),
    ),
    UpdatePhase.restarting => strings.updateRestarting,
    UpdatePhase.current => strings.updateCurrent,
    _ => switch (updates.lastSuccess) {
      true => strings.updateDone(updates.lastVersion!),
      false => strings.updateFailed,
      null =>
        updates.build!.distribution == Distribution.portable
            ? strings.updatePortable
            : strings.updateInstalled,
    },
  };
}

List<Widget> updateSettings(BuildContext context) {
  final updates = UpdateScope.of(context);
  final build = updates?.build;
  if (updates == null || build == null) return const [];
  final strings = AppLocalizations.of(context);
  final (label, action) = switch (updates.phase) {
    UpdatePhase.ready => (strings.updateRestart, updates.restart),
    UpdatePhase.checking ||
    UpdatePhase.downloading => (strings.updateCancel, updates.cancel),
    UpdatePhase.restarting => (strings.updateRestart, null),
    UpdatePhase.available => (strings.updateDownload, updates.download),
    UpdatePhase.failed
        when updates.problem == UpdateProblem.network &&
            updates.update != null =>
      (strings.retry, updates.download),
    _ => (strings.updateCheck, updates.check),
  };
  return [
    SettingsRow(
      icon: Symbols.system_update_alt_rounded,
      title: strings.updatesTitle,
      subtitle: Text(
        build.direct ? _status(updates, strings) : strings.updateSystem,
      ),
      trailing: build.direct
          ? TextButton(onPressed: action, child: Text(label))
          : null,
    ),
    if (build.direct)
      SettingsRow(
        icon: Symbols.sync_rounded,
        title: strings.updateAutomatic,
        subtitle: Text(strings.updateAutomaticHelp),
        trailing: Switch(
          value: updates.automatic,
          onChanged: updates.setAutomatic,
        ),
        onTap: () => updates.setAutomatic(!updates.automatic),
      ),
  ];
}

class UpdateReminder extends StatefulWidget {
  const UpdateReminder({required this.child, super.key});

  final Widget child;

  @override
  State<UpdateReminder> createState() => _UpdateReminderState();
}

class _UpdateReminderState extends State<UpdateReminder> {
  AppNotice? _notice;
  UpdatePhase? _phase;
  UpdateProblem? _problem;
  bool _requested = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final updates = UpdateScope.of(context);
    if (updates == null ||
        (updates.phase == _phase && updates.problem == _problem)) {
      return;
    }
    _phase = updates.phase;
    _problem = updates.problem;
    _notice?.close();
    _notice = null;
    if (_phase == UpdatePhase.idle) _requested = false;
    if (!updates.suggestDownload &&
        !(_requested &&
            (_phase == UpdatePhase.ready ||
                _phase == UpdatePhase.failed ||
                _phase == UpdatePhase.available))) {
      return;
    }
    final strings = AppLocalizations.of(context);
    final ready = _phase == UpdatePhase.ready;
    final failed = _phase == UpdatePhase.failed;
    _notice = AppNotifications.of(context).show(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        persist: false,
        duration: const Duration(seconds: 9),
        hitTestBehavior: HitTestBehavior.deferToChild,
        content: Text(_status(updates, strings)),
        action: SnackBarAction(
          label: ready
              ? strings.updateRestart
              : failed
              ? strings.retry
              : strings.updateDownload,
          onPressed: () {
            if (!mounted || _phase != updates.phase) return;
            if (ready) {
              updates.restart();
            } else if (failed) {
              if (updates.problem == UpdateProblem.network &&
                  updates.update != null) {
                updates.download();
              } else {
                updates.check();
              }
            } else {
              _requested = true;
              updates.download();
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
