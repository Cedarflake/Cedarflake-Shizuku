import 'package:flutter/rendering.dart' show RenderSliver;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../../../app/presentation/track_list_locator.dart';
import '../../../../app/presentation/track_list_physics.dart';
import '../../domain/library_browse.dart';
import '../../domain/library_snapshot.dart';
import '../motion/recent_song_motion.dart';
import 'song_selection.dart';
import 'song_tile.dart';

class LibrarySongLocator extends TrackListLocator {
  LibrarySongLocator({super.pinnedExtent});

  final rows = GlobalKey();
  List<TrackSummary>? _tracks;
  LibraryTrackReference? _song;
  int _index = -1;

  void select(List<TrackSummary> tracks, LibraryTrackReference? song) {
    if (!identical(tracks, _tracks) || _song != song) {
      _tracks = tracks;
      _song = song;
      _index = song == null
          ? -1
          : tracks.indexWhere(
              (t) => song.id != null
                  ? t.id == song.id
                  : p.equals(t.path, song.path),
            );
    }
    update(_index < 0 ? null : _bounds);
  }

  TrackBounds? _bounds(ScrollPosition position) {
    final sliver = rows.currentContext?.findRenderObject() as RenderSliver?;
    if (sliver == null || sliver.geometry == null || _index < 0) return null;
    final extent = sliver.geometry!.scrollExtent / _tracks!.length;
    final start = sliver.constraints.precedingScrollExtent + _index * extent;
    return (start: start, end: start + extent);
  }
}

class LibrarySongsView extends StatelessWidget {
  const LibrarySongsView({
    required this.tracks,
    required this.selection,
    this.locator,
    this.listKey = const PageStorageKey('library-songs'),
    this.prefix = const [],
    this.physics,
    this.rowPadding = EdgeInsets.zero,
    this.playTrack,
    this.compact = false,
    this.animateRecent = false,
    this.onCollection,
    super.key,
  });

  final List<TrackSummary> tracks;
  final SongSelectionState selection;
  final LibrarySongLocator? locator;
  final Key listKey;
  final List<Widget> prefix;
  final ScrollPhysics? physics;
  final EdgeInsetsGeometry rowPadding;
  final ValueChanged<TrackSummary>? playTrack;
  final bool compact;
  final bool animateRecent;
  final void Function(BuildContext, LibraryGroup)? onCollection;

  @override
  Widget build(BuildContext context) {
    Widget song(BuildContext context, int index) => SongTile(
      key: ValueKey(tracks[index].id),
      track: tracks[index],
      index: index,
      selection: selection,
      playTrack: playTrack,
      compact: compact,
      onCollection: onCollection,
    );
    final prototype = SongTile.prototype(compact: compact);
    final view = CustomScrollView(
      key: listKey,
      primary: false,
      controller: locator?.scroll,
      physics: physics ?? TrackListPhysics(),
      scrollCacheExtent: TrackListPhysics.cacheExtent,
      slivers: [
        ...prefix,
        if (tracks.isNotEmpty)
          SliverPadding(
            padding: rowPadding,
            sliver: animateRecent
                ? RecentSongSliver(
                    key: locator?.rows,
                    tracks: tracks,
                    prototypeItem: prototype,
                    itemBuilder: song,
                  )
                : SliverPrototypeExtentList(
                    key: locator?.rows,
                    prototypeItem: prototype,
                    delegate: SliverChildBuilderDelegate(
                      song,
                      childCount: tracks.length,
                    ),
                  ),
          ),
      ],
    );
    return FocusTraversalGroup(child: locator?.observe(view) ?? view);
  }
}
