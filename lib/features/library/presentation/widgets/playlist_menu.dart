import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/presentation/action_menu_button.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/library_snapshot.dart';
import '../../domain/personal_library.dart';
import '../dialogs/playlist_actions.dart';
import '../dialogs/playlist_editor.dart';
import 'song_actions.dart';

class PlaylistMenu extends StatelessWidget {
  const PlaylistMenu({
    required this.playlist,
    this.tracks,
    this.onDeleted,
    super.key,
  });

  final Playlist playlist;
  final List<TrackSummary>? tracks;
  final VoidCallback? onDeleted;

  @override
  Widget build(BuildContext context) {
    final actions = SongActions.of(context);
    final library = actions.library;
    final s = AppLocalizations.of(context);
    final ids = playlist.trackIds;
    List<TrackSummary> ordered() => tracks ?? library.lists.ordered(ids);
    final hasSongs = tracks?.isNotEmpty ?? ids.isNotEmpty;
    final playable =
        tracks?.any((track) => track.playable) ??
        ids.any((id) => library.trackById(id)?.playable ?? false);
    return ActionMenuButton(
      tooltip: onDeleted == null
          ? '${s.playlistActions} · ${playlist.name}'
          : s.playlistActions,
      children: [
        MenuItemButton(
          leadingIcon: const Icon(Symbols.edit_rounded),
          onPressed: () => editPlaylist(context, library, playlist: playlist),
          child: Text(s.editPlaylist),
        ),
        if (hasSongs && actions.enqueue != null)
          MenuItemButton(
            leadingIcon: const Icon(Symbols.queue_music_rounded),
            onPressed: playable
                ? () => actions.enqueue!(ordered(), next: false)
                : null,
            child: Text(s.addToQueue),
          ),
        if (hasSongs && actions.addToPlaylist != null)
          MenuItemButton(
            leadingIcon: const Icon(Symbols.playlist_add_rounded),
            onPressed: () => actions.addToPlaylist!(context, ordered()),
            child: Text(s.addToPlaylist),
          ),
        MenuItemButton(
          leadingIcon: const Icon(Symbols.file_upload_rounded),
          onPressed: library.media == null
              ? null
              : () => exportPlaylist(context, playlist.name, ordered()),
          child: Text(s.exportPlaylist),
        ),
        MenuItemButton(
          leadingIcon: const Icon(Symbols.delete_rounded),
          onPressed: () async {
            if (await confirmDeletePlaylist(context, playlist) &&
                context.mounted) {
              onDeleted?.call();
            }
          },
          child: Text(s.deletePlaylist),
        ),
      ],
    );
  }
}
