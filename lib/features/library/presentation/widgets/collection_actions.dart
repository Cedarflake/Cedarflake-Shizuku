import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../l10n/app_localizations.dart';
import '../../domain/library_browse.dart';
import '../../domain/library_snapshot.dart';
import 'collection_play_control.dart';
import 'expanding_play_button.dart';
import 'song_actions.dart';

/// Playback actions keep the same order and width rules across collection headers.
class CollectionActions extends StatelessWidget {
  const CollectionActions({
    required this.availableWidth,
    required this.onPlay,
    required this.select,
    this.tracks = const [],
    this.album = false,
    super.key,
  });

  final double availableWidth;
  final ValueChanged<LibrarySelection>? onPlay;
  final LibrarySelection? Function({required bool shuffle}) select;
  final List<TrackSummary> tracks;
  final bool album;

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context);
    final actions = SongActions.of(context);
    final wide = availableWidth >= MediaQuery.textScalerOf(context).scale(650);
    final saved =
        album && actions.library.collections.saved(tracks, album: true);
    final ordered = select(shuffle: false);
    VoidCallback? play(LibrarySelection? selection) {
      return onPlay == null || selection == null
          ? null
          : () => onPlay!(selection);
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CollectionPlayControl(
          source: ordered?.source,
          start: play(ordered),
          builder: (context, command) => ExpandingPlayButton(
            key: const ValueKey('collection-play'),
            expanded: wide,
            icon: command.icon,
            label: command.label,
            onPressed: command.onPressed,
            loading: command.opening,
          ),
        ),
        const SizedBox(width: 6),
        IconButton.filledTonal(
          key: const ValueKey('collection-shuffle'),
          tooltip: s.shufflePlayback,
          onPressed: play(select(shuffle: true)),
          icon: const Icon(Symbols.shuffle_rounded),
        ),
        if (actions.enqueue != null)
          AddToQueueButton(tracks: ordered?.tracks ?? const []),
        if (album && tracks.isNotEmpty)
          IconButton(
            tooltip: saved ? s.unsaveAlbum : s.saveAlbum,
            onPressed: () => actions.favorite(context, tracks, album: true),
            icon: Icon(Symbols.favorite_rounded, fill: saved ? 1 : 0),
          ),
        if (tracks.isNotEmpty && actions.addToPlaylist != null)
          IconButton(
            tooltip: s.addToPlaylist,
            onPressed: () => actions.addToPlaylist!(context, tracks),
            icon: const Icon(Symbols.playlist_add_rounded),
          ),
      ],
    );
  }
}
