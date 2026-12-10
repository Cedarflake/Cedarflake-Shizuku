import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../app/presentation/app_notifications.dart';
import '../../../l10n/app_localizations.dart';
import '../application/library_controller.dart';
import '../domain/library_snapshot.dart';

class LibraryFeedback extends StatefulWidget {
  const LibraryFeedback({
    required this.controller,
    required this.anchorKey,
    required this.contentKey,
    required this.child,
    super.key,
  });

  final LibraryController controller;
  final GlobalKey anchorKey;
  final GlobalKey contentKey;
  final Widget child;

  @override
  State<LibraryFeedback> createState() => _LibraryFeedbackState();
}

class _LibraryFeedbackState extends State<LibraryFeedback> {
  AppNotice? _progress;
  EdgeInsets? _noticeMargin;
  final _scanningSources = <int>{};
  bool _active = false;
  bool _scheduled = false;
  SourceScanState? _completed;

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
      _scanningSources.clear();
    }
    _observe();
  }

  void _observe() {
    final controller = widget.controller;
    final sources = controller.snapshot.sources;
    final active =
        !controller.isRetiring &&
        (controller.importing ||
            controller.stopping ||
            controller.snapshot.scanning);
    _scanningSources.addAll(
      sources
          .where((s) => s.state == SourceScanState.scanning)
          .map((s) => s.id),
    );
    if (_active &&
        !active &&
        !controller.isRetiring &&
        controller.failure == null) {
      final states = sources
          .where(
            (s) =>
                _scanningSources.contains(s.id) ||
                s.path == controller.importPath,
          )
          .map((s) => s.state);
      _completed = states.contains(SourceScanState.unavailable)
          ? SourceScanState.unavailable
          : states.contains(SourceScanState.failed)
          ? SourceScanState.failed
          : states.contains(SourceScanState.stopped)
          ? SourceScanState.stopped
          : states.contains(SourceScanState.complete)
          ? SourceScanState.complete
          : null;
    }
    if (active && !_active) {
      _completed = null;
    }
    _active = active;
    if (_scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (mounted) _updateNotice();
    });
  }

  EdgeInsets _margin() {
    final footer = widget.anchorKey.currentContext?.findRenderObject();
    final anchor =
        footer ?? widget.contentKey.currentContext?.findRenderObject();
    final scaffold = Scaffold.of(context).context.findRenderObject();
    if (anchor is! RenderBox ||
        !anchor.hasSize ||
        scaffold is! RenderBox ||
        !scaffold.hasSize) {
      return const EdgeInsets.all(16);
    }
    final offset =
        anchor.localToGlobal(Offset.zero) - scaffold.localToGlobal(Offset.zero);
    final width = math.min(480.0, anchor.size.width);
    return EdgeInsets.fromLTRB(
      math.max(0, offset.dx),
      0,
      math.max(0, scaffold.size.width - offset.dx - width),
      footer == null ? 16 : math.max(0, scaffold.size.height - offset.dy + 12),
    );
  }

  void _updateNotice() {
    final notifications = AppNotifications.of(context);
    if (_active) {
      final margin = _margin();
      if (_progress != null && margin == _noticeMargin) return;
      _noticeMargin = margin;
      final bar = SnackBar(
        key: const ValueKey('library-scan-notice'),
        behavior: SnackBarBehavior.floating,
        margin: margin,
        hitTestBehavior: HitTestBehavior.deferToChild,
        dismissDirection: DismissDirection.none,
        persist: true,
        content: _ScanProgress(controller: widget.controller),
      );
      if (_progress case final notice?) {
        notice.update(bar);
      } else {
        _progress = notifications.show(bar, ongoing: true);
      }
      return;
    }
    _progress?.close();
    _progress = null;
    _scanningSources.clear();
    final completed = _completed;
    _completed = null;
    if (completed == null) return;
    final strings = AppLocalizations.of(context);
    final text = switch (completed) {
      SourceScanState.complete => strings.scanComplete,
      SourceScanState.stopped => strings.scanStopped,
      SourceScanState.unavailable => strings.sourceUnavailable,
      _ => strings.scanInterrupted,
    };
    notifications.show(
      SnackBar(
        key: const ValueKey('library-scan-result'),
        content: Text(text),
        behavior: SnackBarBehavior.floating,
        margin: _margin(),
        hitTestBehavior: HitTestBehavior.deferToChild,
        persist: false,
      ),
    );
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<SizeChangedLayoutNotification>(
        onNotification: (_) {
          _observe();
          return false;
        },
        child: SizeChangedLayoutNotifier(child: widget.child),
      );

  @override
  void dispose() {
    widget.controller.removeListener(_observe);
    _progress?.close();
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
