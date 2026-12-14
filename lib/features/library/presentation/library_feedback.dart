import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../../app/presentation/app_notifications.dart';
import '../../../l10n/app_localizations.dart';
import '../application/library_controller.dart';
import '../domain/library_snapshot.dart';
import 'scan_issues_dialog.dart';

class LibraryFeedback extends StatefulWidget {
  const LibraryFeedback({
    required this.controller,
    required this.onImport,
    required this.child,
    super.key,
  });

  final LibraryController controller;
  final VoidCallback onImport;
  final Widget child;

  @override
  State<LibraryFeedback> createState() => _LibraryFeedbackState();
}

class _LibraryFeedbackState extends State<LibraryFeedback> {
  AppNotice? _progress;
  AppNotice? _result;
  int? _scanningSourceId;
  String? _reported;
  bool _active = false;
  bool _reviewing = false;
  bool _scheduled = false;
  SourceSummary? _completed;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_observe);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _observe();
  }

  @override
  void didUpdateWidget(LibraryFeedback oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_observe);
      widget.controller.addListener(_observe);
      _active = false;
      _completed = null;
      _scanningSourceId = null;
      _result?.close();
      _progress?.close();
      _progress = null;
    }
    _observe();
  }

  void _observe() {
    final controller = widget.controller;
    if (controller.failure == null) _reported = null;
    final sources = controller.snapshot.sources;
    final active =
        !controller.isRetiring &&
        (controller.reviewing ||
            controller.importing ||
            controller.stopping ||
            controller.snapshot.scanning);
    if (active && !_active) {
      _completed = null;
      _scanningSourceId = null;
    }
    if (active || controller.removing || controller.isRetiring) {
      _result?.close();
      _result = null;
    }
    if (active) {
      _scanningSourceId ??= sources
          .where((s) => s.state == SourceScanState.scanning)
          .firstOrNull
          ?.id;
    }
    if (!_reviewing &&
        _active &&
        !active &&
        !controller.isRetiring &&
        controller.failure == null) {
      // A short scan may finish before its first progress snapshot arrives.
      final path = controller.importPath;
      _completed = sources
          .where(
            (s) => _scanningSourceId != null
                ? s.id == _scanningSourceId
                : path != null && p.windows.equals(s.path, path),
          )
          .firstOrNull;
    }
    _reviewing = controller.reviewing;
    _active = active;
    if (_scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (mounted) _updateNotice();
    });
  }

  void _updateNotice() {
    final notifications = AppNotifications.of(context);
    if (_active) {
      _progress ??= notifications.show(
        SnackBar(
          key: const ValueKey('library-scan-notice'),
          behavior: SnackBarBehavior.floating,
          hitTestBehavior: HitTestBehavior.deferToChild,
          dismissDirection: DismissDirection.none,
          persist: true,
          content: _ScanProgress(controller: widget.controller),
        ),
        kind: AppNoticeKind.ongoing,
      );
      return;
    }
    _progress?.close();
    _progress = null;
    final controller = widget.controller;
    final error = controller.failure;
    if (controller.isRetiring) return;
    if (error != null && _reported != error) {
      _reported = error;
      final s = AppLocalizations.of(context);
      final message = switch (error) {
        'overlap' => s.overlappingSource,
        'mismatch' => s.sourceMismatch,
        'changed' => s.cleanupChanged,
        'unavailable' => s.sourceUnavailable,
        'selection' => s.folderSelectionFailed,
        'busy' => s.scanBusy,
        'sourceLimit' => s.sourceLimit,
        'storage'
            when controller.snapshot.sources.isNotEmpty ||
                controller.snapshot.tracks.isNotEmpty =>
          s.libraryUnavailable,
        _ => null,
      };
      if (message != null) {
        _result = notifications.show(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            persist: false,
            hitTestBehavior: HitTestBehavior.deferToChild,
            content: Text(message),
            action: switch (error) {
              'selection' || 'overlap' => SnackBarAction(
                label: s.chooseAgain,
                onPressed: () {
                  if (mounted) widget.onImport();
                },
              ),
              'storage' => SnackBarAction(
                label: s.retry,
                onPressed: controller.retry,
              ),
              _ => null,
            },
          ),
        );
      }
      return;
    }
    final recovered = widget.controller.takeRecoveredCount();
    if (recovered != null && !widget.controller.isRetiring) {
      final strings = AppLocalizations.of(context);
      _result = notifications.show(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          hitTestBehavior: HitTestBehavior.deferToChild,
          content: Text(
            recovered == 0
                ? strings.reviewDone
                : strings.reviewRecovered(recovered),
          ),
        ),
      );
      return;
    }
    final completed = _completed;
    _completed = null;
    if (completed == null) return;
    final strings = AppLocalizations.of(context);
    final text = switch (completed.state) {
      SourceScanState.complete when completed.hasIssues =>
        strings.scanCompleteWithIssues,
      SourceScanState.complete => strings.scanComplete,
      SourceScanState.stopped => strings.scanStopped,
      SourceScanState.unavailable => strings.sourceUnavailable,
      _ => strings.scanInterrupted,
    };
    _result = notifications.show(
      SnackBar(
        key: const ValueKey('library-scan-result'),
        content: Text(text),
        action: completed.hasIssues
            ? SnackBarAction(
                label: strings.viewScanIssues,
                onPressed: () =>
                    showScanIssues(context, widget.controller, completed),
              )
            : null,
        behavior: SnackBarBehavior.floating,
        hitTestBehavior: HitTestBehavior.deferToChild,
        persist: false,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;

  @override
  void dispose() {
    widget.controller.removeListener(_observe);
    _progress?.close();
    _result?.close();
    super.dispose();
  }
}

class _ScanProgress extends StatelessWidget {
  const _ScanProgress({required this.controller});
  final LibraryController controller;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final strings = AppLocalizations.of(context);
      final count = controller.snapshot.sources
          .where((s) => s.state == SourceScanState.scanning)
          .fold(0, (sum, source) => sum + source.visited);
      return Row(
        children: [
          Expanded(
            child: Text(
              controller.stopping
                  ? strings.stoppingScan
                  : controller.reviewing
                  ? strings.reviewingIssues(controller.snapshot.pendingReviews)
                  : strings.scanningFiles(count),
            ),
          ),
          const SizedBox(width: 12),
          TextButton(
            key: const ValueKey('stop-scan'),
            onPressed: controller.stopping || controller.isRetiring
                ? null
                : controller.stop,
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.inversePrimary,
            ),
            child: Text(strings.stopScan),
          ),
        ],
      );
    },
  );
}
