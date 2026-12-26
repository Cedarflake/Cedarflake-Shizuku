import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/presentation/app_notifications.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/library_controller.dart';
import '../../application/collections/library_collections.dart';
import '../../application/library_failure.dart';
import '../../domain/library_snapshot.dart';
import '../../domain/personal_library.dart';
import '../widgets/collection_artwork.dart';
import 'playlist_editor.dart';
import '../widgets/song_actions.dart';

Future<void> choosePlaylist(BuildContext context, List<TrackSummary> songs) =>
    _choosePlaylist(
      context,
      SongActions.of(context).library,
      PlaylistSelection.tracks(songs),
    );

Future<void> chooseQueuePlaylist(
  BuildContext context,
  LibraryController library,
  List<PlaylistSong> queue,
) async {
  if (library.isRetiring) return;
  final PlaylistSelection selection;
  try {
    selection = await library.collections.fromQueue(queue);
  } on LibraryFailure {
    if (context.mounted && !library.isRetiring) {
      AppNotifications.of(context).show(
        SnackBar(content: Text(AppLocalizations.of(context).playlistError)),
      );
    }
    return;
  }
  if (context.mounted) await _choosePlaylist(context, library, selection);
}

Future<void> _choosePlaylist(
  BuildContext context,
  LibraryController library,
  PlaylistSelection selection,
) async {
  final count = selection.length;
  if (count == 0 || library.isRetiring) return;
  final lists = library.snapshot.personal.playlists;
  final s = AppLocalizations.of(context);
  final notices = AppNotifications.of(context);
  final choice = await showDialog<int>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(s.addToPlaylist),
      constraints: BoxConstraints(
        maxWidth: 440,
        maxHeight: MediaQuery.sizeOf(context).height * .78,
      ),
      contentPadding: const EdgeInsets.only(
        top: 12,
        left: 12,
        right: 12,
        bottom: 16,
      ),
      content: SizedBox(
        width: 400,
        child: ListView.builder(
          shrinkWrap: true,
          itemCount: lists.length + 1,
          itemBuilder: (context, index) {
            if (index == 0) {
              return ListTile(
                leading: const SizedBox.square(
                  dimension: 40,
                  child: Icon(Symbols.add_rounded),
                ),
                title: Text(s.newPlaylist),
                onTap: () => Navigator.pop(context, -1),
              );
            }
            final list = lists[index - 1];
            final existing = library.collections.alreadyIn(list, selection);
            return ListTile(
              leading: SizedBox.square(
                dimension: 40,
                child: PlaylistArtwork(
                  library: library,
                  playlist: list,
                  tracks: library.lists.playlistArt(list),
                  radius: 8,
                ),
              ),
              title: Text(
                list.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: existing
                  ? Tooltip(
                      message: s.alreadyInPlaylist,
                      child: const Icon(Symbols.check_rounded),
                    )
                  : null,
              onTap: existing ? null : () => Navigator.pop(context, list.id),
            );
          },
        ),
      ),
    ),
  );
  if (choice == null || !context.mounted) return;
  if (choice == -1) {
    await editPlaylist(context, library, initial: selection);
    return;
  }
  final added = await SongActions.applyChange(
    context,
    library,
    () => library.collections.append(choice, selection),
  );
  if (added == null || !notices.mounted) return;
  final label = added == 0
      ? s.alreadyInPlaylist
      : added == count
      ? s.playlistAdded(added)
      : s.playlistDuplicates(added, count - added);
  notices.show(SnackBar(content: Text(label)));
}

Future<void> exportPlaylist(
  BuildContext context,
  String title,
  List<TrackSummary> songs,
) async {
  final s = AppLocalizations.of(context);
  final library = SongActions.of(context).library;
  final notices = AppNotifications.of(context);
  final media = library.media;
  if (media == null) return;
  var relative = true;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(s.exportPlaylist),
      constraints: const BoxConstraints(maxWidth: 440),
      scrollable: true,
      content: StatefulBuilder(
        builder: (context, setState) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$title · ${s.groupCount(songs.length)}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            CheckboxListTile(
              value: relative,
              onChanged: (value) => setState(() => relative = value ?? false),
              title: Text(s.relativePaths),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(s.libraryCancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(s.exportPlaylist),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;
  try {
    if (!await media.exportPlaylist(title, songs, relative: relative)) return;
    if (notices.mounted) {
      notices.show(SnackBar(content: Text(s.playlistExported)));
    }
  } catch (_) {
    if (notices.mounted) {
      notices.show(SnackBar(content: Text(s.playlistExportError)));
    }
  }
}

Future<bool> confirmDeletePlaylist(BuildContext context, Playlist list) async {
  final actions = SongActions.of(context);
  final s = AppLocalizations.of(context);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      constraints: const BoxConstraints(maxWidth: 460),
      scrollable: true,
      title: Text(s.deletePlaylist),
      content: Text(s.deletePlaylistConfirm(list.name)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(s.libraryCancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(s.deletePlaylist),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return false;
  return (await actions.change(
        context,
        () => actions.library.collections.deletePlaylist(list),
      )) !=
      null;
}
