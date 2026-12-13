import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../../app/presentation/app_notifications.dart';
import '../../../app/presentation/shizuku_scroll_behavior.dart';
import '../../../l10n/app_localizations.dart';
import '../application/library_controller.dart';
import '../domain/library_snapshot.dart';

Future<void> showScanIssues(
  BuildContext context,
  LibraryController controller,
  SourceSummary source,
) async {
  final List<ScanIssue> issues;
  try {
    issues = await controller.scanIssues(source);
  } catch (_) {
    if (context.mounted && !controller.isRetiring) {
      AppNotifications.of(context).show(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          hitTestBehavior: HitTestBehavior.deferToChild,
          content: Text(AppLocalizations.of(context).scanIssuesUnavailable),
        ),
      );
    }
    return;
  }
  if (!context.mounted || controller.isRetiring || issues.isEmpty) return;
  await showDialog<void>(
    context: context,
    builder: (context) => _ScanIssuesDialog(issues: issues),
  );
}

class _ScanIssuesDialog extends StatelessWidget {
  const _ScanIssuesDialog({required this.issues});

  final List<ScanIssue> issues;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return AlertDialog(
      constraints: BoxConstraints(
        maxWidth: 560,
        maxHeight: (MediaQuery.sizeOf(context).height * .7).clamp(0.0, 560.0),
      ),
      titlePadding: EdgeInsets.zero,
      title: Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
        child: Text(strings.scanIssues),
      ),
      contentPadding: const EdgeInsets.symmetric(vertical: 16),
      content: SizedBox(
        width: 488,
        child: ListView.separated(
          shrinkWrap: true,
          primary: false,
          padding: ShizukuScrollBehavior.contentPadding(horizontal: 24),
          itemCount: issues.length == ScanIssue.displayLimit
              ? issues.length + 1
              : issues.length,
          separatorBuilder: (_, _) => const Divider(height: 32),
          itemBuilder: (context, index) {
            if (index == issues.length) {
              return Text(
                strings.scanIssueLimit(ScanIssue.displayLimit),
                style: theme.textTheme.bodySmall,
              );
            }
            final issue = issues[index];
            final reason = switch (issue.kind) {
              ScanIssueKind.skipped => strings.skippedFile,
              ScanIssueKind.metadata => strings.unreadableMetadata,
              ScanIssueKind.inspection => strings.unreadableEntry,
              ScanIssueKind.unplayable => strings.audioPlaybackFailed,
            };
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.windows.basename(issue.path),
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(reason),
                const SizedBox(height: 8),
                SelectableText(
                  issue.path,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(MaterialLocalizations.of(context).closeButtonLabel),
        ),
      ],
    );
  }
}
