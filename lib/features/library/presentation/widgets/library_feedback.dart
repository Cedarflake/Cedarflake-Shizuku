import 'package:material_ui/material_ui.dart';

import '../../../../app/presentation/app_notifications.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/library_activity.dart';
import '../../application/library_controller.dart';
import '../../application/library_failure.dart';
import '../../domain/library_snapshot.dart';
import '../dialogs/scan_issues_dialog.dart';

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
  bool _scheduled = false;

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
      _result?.close();
      _result = null;
      _progress?.close();
      _progress = null;
    }
    _observe();
  }

  void _observe() {
    if (widget.controller.dismissResult) {
      _result?.close();
      _result = null;
    }
    if (_scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (mounted) _updateNotice();
    });
  }

  void _updateNotice() {
    final notifications = AppNotifications.of(context);
    if (widget.controller.progress != null) {
      _progress ??= notifications.show(
        SnackBar(
          key: const ValueKey('library-scan-notice'),
          behavior: SnackBarBehavior.floating,
          hitTestBehavior: HitTestBehavior.deferToChild,
          dismissDirection: DismissDirection.none,
          persist: true,
          content: _LibraryProgress(controller: widget.controller),
        ),
        kind: AppNoticeKind.ongoing,
      );
      return;
    }
    _progress?.close();
    _progress = null;
    final controller = widget.controller;
    final notice = controller.takeNotice();
    if (notice case LibraryProblem(failure: final error)) {
      final s = AppLocalizations.of(context);
      final message = switch (error) {
        LibraryFailure.overlap => s.overlappingSource,
        LibraryFailure.mismatch => s.sourceMismatch,
        LibraryFailure.changed => s.cleanupChanged,
        LibraryFailure.unavailable => s.sourceUnavailable,
        LibraryFailure.selection => s.folderSelectionFailed,
        LibraryFailure.busy => s.scanBusy,
        LibraryFailure.sourceLimit => s.sourceLimit,
        LibraryFailure.storage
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
              LibraryFailure.selection ||
              LibraryFailure.overlap => SnackBarAction(
                label: s.chooseAgain,
                onPressed: () {
                  if (mounted) widget.onImport();
                },
              ),
              LibraryFailure.storage => SnackBarAction(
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
    if (notice case PlaylistImported(:final result)) {
      final s = AppLocalizations.of(context);
      final status = [
        s.playlistImported(result.added),
        if (result.unavailable > 0) s.playlistUnavailable(result.unavailable),
        if (result.duplicates > 0) s.playlistRepeated(result.duplicates),
        if (result.skipped > 0) s.playlistSkipped(result.skipped),
      ];
      _result = notifications.show(SnackBar(content: Text(status.join(' · '))));
      return;
    }
    if (notice case PlaylistImportFailed(:final failure)) {
      final s = AppLocalizations.of(context);
      _result = notifications.show(
        SnackBar(
          content: Text(
            failure == LibraryFailure.busy
                ? s.libraryBusy
                : s.playlistImportError,
          ),
        ),
      );
      return;
    }
    if (notice case ReviewFinished(:final recovered)) {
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
    if (notice is! ScanFinished) return;
    final completed = notice.source;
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

class _LibraryProgress extends StatelessWidget {
  const _LibraryProgress({required this.controller});
  final LibraryController controller;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final strings = AppLocalizations.of(context);
      final progress = controller.progress;
      if (progress == null) return const SizedBox.shrink();
      return Row(
        children: [
          Expanded(
            child: Text(switch (progress.phase) {
              LibraryPhase.importingPlaylist => strings.playlistImporting,
              LibraryPhase.stoppingPlaylist => strings.stoppingPlaylistImport,
              LibraryPhase.stopping => strings.stoppingScan,
              LibraryPhase.reviewing => strings.reviewingIssues(progress.count),
              LibraryPhase.scanning => strings.scanningFiles(progress.count),
              LibraryPhase.checkingFolder => strings.checkingFolder(
                progress.count,
              ),
            }),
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
