import 'dart:async';

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../../app/presentation/app_notifications.dart';
import '../../../app/presentation/explorer_actions.dart';
import '../../../app/presentation/shizuku_scroll_behavior.dart';
import '../../../l10n/app_localizations.dart';
import '../application/library_controller.dart';
import '../application/library_gateway.dart';
import '../domain/library_snapshot.dart';

Future<void> showScanIssues(
  BuildContext context,
  LibraryController controller,
  SourceSummary source, {
  bool retryAll = false,
}) async {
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
    builder: (context) => _ScanIssuesDialog(
      controller: controller,
      source: source,
      issues: issues,
      retryAll: retryAll,
    ),
  );
}

class _ScanIssuesDialog extends StatefulWidget {
  const _ScanIssuesDialog({
    required this.controller,
    required this.source,
    required this.issues,
    required this.retryAll,
  });

  final LibraryController controller;
  final SourceSummary source;
  final bool retryAll;
  final List<ScanIssue> issues;

  @override
  State<_ScanIssuesDialog> createState() => _ScanIssuesDialogState();
}

class _ScanIssuesDialogState extends State<_ScanIssuesDialog> {
  late List<ScanIssue> issues = widget.issues;
  bool _running = false;
  bool _stopping = false;
  String? _message;
  int _action = 0;

  bool get _online => widget.source.state != SourceScanState.unavailable;

  @override
  void initState() {
    super.initState();
    if (widget.retryAll && _online) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && ModalRoute.of(context)?.isCurrent == true) {
          unawaited(_retry());
        }
      });
    }
  }

  Future<void> _reveal(ScanIssue issue) async {
    final action = ++_action;
    final opened = await ExplorerActions.revealEntry(context, issue.path);
    if (!mounted || action != _action) return;
    setState(
      () => _message = opened
          ? null
          : AppLocalizations.of(context).explorerUnavailable,
    );
  }

  Future<void> _retry([ScanIssue? issue]) async {
    if (_running) return;
    final strings = AppLocalizations.of(context);
    final controller = widget.controller;
    setState(() {
      _action++;
      _running = true;
      _message = strings.retryingIssues;
    });
    try {
      final result = await controller.retryScanIssues(
        widget.source,
        issue: issue,
      );
      if (!mounted) return;
      issues = result.issues;
      _message = issues.isEmpty
          ? null
          : issue == null
          ? strings.issuesRemaining(result.remaining)
          : result.remaining == 0
          ? strings.issueResolved
          : strings.issueUnresolved;
    } catch (error) {
      if (!mounted || controller.isRetiring) return;
      _message = switch (error) {
        LibraryFailure(code: 'stopped') => strings.retryStopped,
        LibraryFailure(code: 'unavailable') => strings.folderUnavailable,
        LibraryFailure(code: 'busy') => strings.scanRunning,
        _ => strings.retryIssuesUnavailable,
      };
      try {
        issues = await controller.scanIssues(widget.source);
      } catch (_) {
        // Keep the last list available for a later retry.
      }
    } finally {
      if (mounted) {
        setState(() {
          _running = false;
          _stopping = false;
        });
      }
    }
  }

  Future<void> _stop() async {
    if (mounted) setState(() => _stopping = true);
    try {
      await widget.controller.stopIssueRetry();
    } catch (_) {
      if (mounted && _running) setState(() => _stopping = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return PopScope(
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (didPop && _running && !_stopping) unawaited(_stop());
      },
      child: AlertDialog(
        constraints: BoxConstraints(
          maxWidth: 560,
          maxHeight: (MediaQuery.sizeOf(context).height * .7).clamp(0.0, 560.0),
        ),
        titlePadding: EdgeInsets.zero,
        title: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
          child: Wrap(
            spacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(strings.scanIssues),
              if (_message != null)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _stopping ? strings.stoppingScan : _message!,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          ),
        ),
        contentPadding: const EdgeInsets.symmetric(vertical: 16),
        content: SizedBox(
          width: 488,
          child: issues.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Text(strings.noScanIssues),
                )
              : ListView.separated(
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
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    p.windows.basename(issue.path),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleMedium,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(reason),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: strings.openInExplorer,
                              onPressed: _running ? null : () => _reveal(issue),
                              icon: const Icon(Symbols.folder_open_rounded),
                            ),
                            if (_online)
                              IconButton(
                                tooltip: strings.retry,
                                onPressed: _running
                                    ? null
                                    : () => _retry(issue),
                                icon: const Icon(Symbols.replay_rounded),
                              ),
                          ],
                        ),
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
          if (_running)
            TextButton(
              onPressed: _stopping ? null : _stop,
              child: Text(strings.stopScan),
            )
          else if (_online && issues.isNotEmpty)
            TextButton(onPressed: _retry, child: Text(strings.retryAllIssues)),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(MaterialLocalizations.of(context).closeButtonLabel),
          ),
        ],
      ),
    );
  }
}
