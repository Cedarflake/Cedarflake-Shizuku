import 'dart:async';

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../../../app/presentation/app_notifications.dart';
import '../../../../app/presentation/explorer_actions.dart';
import '../../../../app/presentation/shizuku_scroll_behavior.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/library_controller.dart';
import '../../application/library_failure.dart';
import '../../application/synchronization/scan_issue_window.dart';
import '../../domain/library_snapshot.dart';

Future<void> showScanIssues(
  BuildContext context,
  LibraryController controller,
  SourceSummary source, {
  bool retryAll = false,
}) async {
  final ScanIssuePage issues;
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
  if (!context.mounted || controller.isRetiring || issues.total == 0) return;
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
  final ScanIssuePage issues;

  @override
  State<_ScanIssuesDialog> createState() => _ScanIssuesDialogState();
}

class _ScanIssuesDialogState extends State<_ScanIssuesDialog> {
  late final ScanIssueWindow issues;
  bool _running = false;
  bool _stopping = false;
  String? _message;
  int _action = 0;

  bool get _online => widget.source.state != SourceScanState.unavailable;

  @override
  void initState() {
    super.initState();
    issues = ScanIssueWindow(
      widget.issues,
      (page) => widget.controller.scanIssues(widget.source, page: page),
    )..addListener(_onPage);
    if (widget.retryAll && _online) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && ModalRoute.of(context)?.isCurrent == true) {
          unawaited(_retry());
        }
      });
    }
  }

  void _onPage() => setState(() {});

  @override
  void dispose() {
    issues.dispose();
    super.dispose();
  }

  Future<void> _reveal(ScanIssue issue) async {
    final action = ++_action;
    final opened = await ExplorerActions.revealEntry(context, issue.path);
    if (!mounted || action != _action) return;
    setState(
      () => _message = opened
          ? null
          : AppLocalizations.of(context).fileManagerUnavailable,
    );
  }

  Future<void> _retry([ScanIssue? issue]) async {
    if (_running) return;
    final strings = AppLocalizations.of(context);
    final controller = widget.controller;
    issues.pause();
    setState(() {
      _action++;
      _running = true;
      _message = strings.retryingIssues;
    });
    String? message;
    try {
      final remaining = await controller.retryScanIssues(
        widget.source,
        issue: issue,
      );
      message = issue == null
          ? strings.issuesRetried
          : remaining == 0
          ? strings.issueResolved
          : strings.issueUnresolved;
    } catch (error) {
      message = switch (error) {
        LibraryFailure.stopped => strings.retryStopped,
        LibraryFailure.unavailable => strings.folderUnavailable,
        LibraryFailure.busy => strings.scanRunning,
        _ => strings.retryIssuesUnavailable,
      };
    }
    if (!mounted || controller.isRetiring) return;
    await issues.reload();
    if (!mounted) return;
    setState(() {
      _message = issues.total == 0 ? null : message;
      _running = false;
      _stopping = false;
    });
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
              Text(
                strings.scanIssueCount(issues.total),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              if (issues.failed && !_running)
                TextButton(onPressed: issues.reload, child: Text(strings.retry))
              else if (_message != null)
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
          child: issues.total == 0
              ? Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Text(strings.noScanIssues),
                )
              : ListView.separated(
                  physics: const _IssueListPhysics(),
                  shrinkWrap: true,
                  primary: false,
                  padding: ShizukuScrollBehavior.contentPadding(horizontal: 24),
                  itemCount: issues.total,
                  separatorBuilder: (_, _) => const Divider(height: 32),
                  itemBuilder: (context, index) {
                    final issue = issues.itemAt(index);
                    if (issue == null) {
                      return SizedBox(
                        height: 88,
                        child: Center(
                          child: issues.failed
                              ? Text(strings.scanIssuesUnavailable)
                              : const LinearProgressIndicator(),
                        ),
                      );
                    }
                    final reason = switch (issue.kind) {
                      ScanIssueKind.skipped => strings.skippedFile,
                      ScanIssueKind.metadata => strings.unreadableMetadata,
                      ScanIssueKind.inspection => strings.unreadableEntry,
                      ScanIssueKind.unplayable => strings.audioPlaybackFailed,
                    };
                    return Column(
                      key: ValueKey(issue.path),
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    p.basename(issue.path),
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
                              tooltip: strings.openInFileManager,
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
          else if (_online && issues.total > 0)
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

class _IssueListPhysics extends ScrollPhysics {
  const _IssueListPhysics({super.parent});

  @override
  _IssueListPhysics applyTo(ScrollPhysics? ancestor) =>
      _IssueListPhysics(parent: buildParent(ancestor));

  @override
  double adjustPositionForNewDimensions({
    required ScrollMetrics oldPosition,
    required ScrollMetrics newPosition,
    required bool isScrolling,
    required double velocity,
  }) {
    // A thumb drag can reach the estimated end before the last paths wrap.
    if (oldPosition.maxScrollExtent > 0 &&
        newPosition.pixels == oldPosition.maxScrollExtent &&
        newPosition.maxScrollExtent.isFinite &&
        newPosition.maxScrollExtent > oldPosition.maxScrollExtent) {
      return newPosition.maxScrollExtent;
    }
    return super.adjustPositionForNewDimensions(
      oldPosition: oldPosition,
      newPosition: newPosition,
      isScrolling: isScrolling,
      velocity: velocity,
    );
  }
}
