import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../../../app/presentation/action_menu_button.dart';
import '../../../../app/presentation/explorer_actions.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/library_browse.dart';
import '../library_labels.dart';
import 'collection_tile.dart';
import 'library_prints.dart';

class GroupSliver extends StatelessWidget {
  const GroupSliver({
    required this.groups,
    required this.onOpen,
    this.shareCover = false,
    this.skipAlbum,
    this.albumAction,
    super.key,
  });
  final bool shareCover;
  final int? skipAlbum;
  final Widget Function(LibraryGroup)? albumAction;
  final List<LibraryGroup> groups;
  final void Function(BuildContext, LibraryGroup) onOpen;

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context);
    final kind = groups.first.key.section;
    if (kind == LibrarySection.folders) {
      return CollectionGrid(
        style: CollectionGridStyle.folder,
        itemCount: groups.length,
        itemBuilder: (context, index) {
          final group = groups[index];
          final folder = group.key.directory!;
          return FolderTile(
            key: ValueKey(group.key),
            index: index,
            group: group,
            onOpen: () => onOpen(context, group),
            actions: ActionMenuButton(
              key: ValueKey('folder-menu-$folder'),
              tooltip: s.sourceActions,
              children: [ExplorerActions.item(context, folder, folder: true)],
            ),
          );
        },
      );
    }
    if (kind == LibrarySection.albums) {
      final skip = skipAlbum;
      return CollectionGrid(
        preferredSide: skip == null ? null : 174,
        style: albumAction == null
            ? CollectionGridStyle.album
            : CollectionGridStyle.savedAlbum,
        itemCount: groups.length - (skip == null ? 0 : 1),
        itemBuilder: (context, index) {
          final group =
              groups[skip != null && index >= skip ? index + 1 : index];
          final folder = group.key.directory!;
          return Tooltip(
            key: ValueKey(group.key),
            message: folder,
            child: CollectionTile.album(
              album: group,
              shareCover: shareCover,
              trailing: albumAction?.call(group),
              title: groupName(s, group),
              subtitle: group.title == null
                  ? p.basename(folder)
                  : group.artist ?? p.basename(folder),
              onOpen: (tile) => onOpen(tile, group),
            ),
          );
        },
      );
    }
    return CategoryGrid(groups: groups, onOpen: onOpen);
  }
}
