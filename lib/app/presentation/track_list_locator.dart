import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';

typedef TrackBounds = ({double start, double end});

/// A list supplies the current row's bounds in scroll coordinates. The row
/// itself need not be mounted, even when it is thousands of items away.
class TrackListLocator {
  TrackListLocator({this.pinnedExtent = 0}) {
    scroll.addListener(_schedule);
  }

  final double pinnedExtent;
  final scroll = ScrollController();
  final _offscreen = ValueNotifier(false);
  TrackBounds? Function(ScrollPosition)? _target;
  bool _scheduled = false;
  bool _disposed = false;

  void update(TrackBounds? Function(ScrollPosition)? target) {
    _target = target;
    _schedule();
  }

  void _schedule() {
    if (_scheduled || _disposed) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!_disposed) _refresh();
    });
  }

  ScrollPosition? get _position {
    if (scroll.positions.length != 1) return null;
    final position = scroll.position;
    return position.hasContentDimensions &&
            position.hasViewportDimension &&
            position.maxScrollExtent > position.minScrollExtent
        ? position
        : null;
  }

  void _refresh() {
    final position = _position;
    final row = position == null ? null : _target?.call(position);
    _offscreen.value =
        position != null &&
        row != null &&
        ((pinnedExtent > 0 ? (row.start + row.end) / 2 : row.end) <=
                position.pixels + pinnedExtent ||
            row.start >= position.pixels + position.viewportDimension);
  }

  void reveal() {
    final position = _position;
    if (position == null) return;
    final row = _target?.call(position);
    if (row == null) return;
    final offset =
        (row.start + row.end - position.viewportDimension - pinnedExtent) / 2;
    position.jumpTo(
      offset.clamp(position.minScrollExtent, position.maxScrollExtent),
    );
  }

  Widget observe(Widget child) =>
      NotificationListener<ScrollMetricsNotification>(
        onNotification: (notification) {
          if (notification.depth == 0) _refresh();
          return false;
        },
        child: child,
      );

  Widget button(Key key) => ValueListenableBuilder<bool>(
    valueListenable: _offscreen,
    builder: (context, visible, _) => visible
        ? IconButton(
            key: key,
            tooltip: AppLocalizations.of(context).locatePlayingTrack,
            onPressed: reveal,
            icon: const Icon(Symbols.my_location_rounded),
          )
        : const SizedBox.shrink(),
  );

  void dispose() {
    _disposed = true;
    scroll.dispose();
    _offscreen.dispose();
  }
}
