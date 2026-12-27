import 'dart:math' as math;

import 'package:flutter/rendering.dart' show RenderSliverMultiBoxAdaptor;
import 'package:material_ui/material_ui.dart';

import '../../domain/library_snapshot.dart';
import 'browse_motion.dart';

/// Move the last played song with its existing controls and artwork. Only the
/// mounted prefix can participate, even when history contains thousands of rows.
class RecentSongSliver extends StatefulWidget {
  const RecentSongSliver({
    required this.tracks,
    required this.prototypeItem,
    required this.itemBuilder,
    super.key,
  });

  final List<TrackSummary> tracks;
  final Widget prototypeItem;
  final IndexedWidgetBuilder itemBuilder;

  @override
  State<RecentSongSliver> createState() => _RecentSongSliverState();
}

class _RecentSongSliverState extends State<RecentSongSliver>
    with SingleTickerProviderStateMixin {
  late final _movement = AnimationController(
    vsync: this,
    duration: Durations.medium2,
    value: 1,
  );
  Map<int, double> _origins = const {};
  Map<int, int> _ranks = const {};
  bool _reduced = false;

  double _position(int index) {
    final from = _origins[index];
    if (from == null) return index.toDouble();
    return from + (index - from) * Easing.standard.transform(_movement.value);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = reduceBrowseMotion(context);
    if (_reduced && _movement.isAnimating) _movement.value = 1;
  }

  @override
  void didUpdateWidget(RecentSongSliver oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget.tracks;
    final tracks = widget.tracks;
    if (identical(old, tracks)) return;
    _ranks = const {};
    if (old.first.id == tracks.first.id) {
      if (_movement.isAnimating &&
          _origins.keys.any(
            (i) =>
                i >= tracks.length ||
                i >= old.length ||
                tracks[i].id != old[i].id,
          )) {
        _movement.value = 1;
      }
      return;
    }
    final rows = context.findRenderObject()! as RenderSliverMultiBoxAdaptor;
    final last = rows.lastChild;
    // Don't pull the viewport to the top while browsing older songs.
    if (last == null ||
        rows.constraints.scrollOffset >=
            rows.geometry!.scrollExtent / old.length ||
        tracks.length < 2 ||
        tracks[1].id != old.first.id) {
      _origins = const {};
      _movement.value = 1;
      return;
    }
    final end = math.min(rows.indexOf(last) + 1, old.length);
    final previous = {for (int i = 0; i < end; i++) old[i].id: _position(i)};
    _ranks = {
      for (int i = 0; i < math.min(end + 1, tracks.length); i++)
        tracks[i].id: i,
    };
    _origins = {
      0: previous[tracks.first.id] ?? -1,
      for (final e in previous.entries)
        if (_ranks[e.key] case final int i when i > 0 && i != e.value)
          i: e.value,
    };
    if (!_reduced) _movement.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) => SliverPrototypeExtentList(
    prototypeItem: widget.prototypeItem,
    delegate: SliverChildBuilderDelegate(
      (context, index) => AnimatedBuilder(
        key: ValueKey(widget.tracks[index].id),
        animation: _origins.containsKey(index)
            ? _movement
            : kAlwaysCompleteAnimation,
        child: IndexedSemantics(
          index: index,
          child: RepaintBoundary(child: widget.itemBuilder(context, index)),
        ),
        builder: (context, child) {
          final y = _position(index);
          // A new arrival starts just above the list. Otherwise keep the
          // promoted row unobstructed as it passes its former neighbors.
          final gap = index == 0 ? -1 - y : _position(0) - y;
          final overlap = gap.abs() < 1;
          return FractionalTranslation(
            translation: Offset(0, y - index),
            child: ClipRect(
              clipBehavior: overlap ? Clip.hardEdge : Clip.none,
              clipper: overlap ? _RowOverlap(gap) : null,
              child: child,
            ),
          );
        },
      ),
      // Keep the translation outside the normal wrappers so pointer and
      // accessibility coordinates follow the row beyond its new slot.
      addSemanticIndexes: false,
      addRepaintBoundaries: false,
      findChildIndexCallback: (key) => _ranks[(key as ValueKey<int>).value],
      childCount: widget.tracks.length,
    ),
  );

  @override
  void dispose() {
    _movement.dispose();
    super.dispose();
  }
}

/// A sliver paints the first row first. Cut its footprint out of passing rows
/// so two titles never share the same pixels or pointer targets.
class _RowOverlap extends CustomClipper<Rect> {
  const _RowOverlap(this.gap);
  final double gap;

  @override
  Rect getClip(Size size) => Rect.fromLTWH(
    0,
    gap < 0 ? (1 + gap) * size.height : 0,
    size.width,
    size.height * gap.abs(),
  );

  @override
  bool shouldReclip(_RowOverlap oldClipper) => oldClipper.gap != gap;
}
