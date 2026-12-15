import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../../app/presentation/action_menu_button.dart';
import '../../../app/presentation/explorer_actions.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/library_browse.dart';
import 'collection_header.dart';
import 'collection_tile.dart';
import 'library_item_shape.dart';

class GroupSliver extends StatelessWidget {
  const GroupSliver({
    required this.groups,
    required this.onOpen,
    this.shareCover = false,
    super.key,
  });
  final bool shareCover;
  final List<LibraryGroup> groups;
  final void Function(BuildContext, LibraryGroup) onOpen;

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context);
    final kind = groups.first.key.section;
    if (kind == LibrarySection.folders) {
      return CollectionGrid(
        withActions: true,
        itemCount: groups.length,
        itemBuilder: (context, index) {
          final group = groups[index];
          final folder = group.key.directory!;
          return FolderTile(
            key: ValueKey(group.key),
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
      return CollectionGrid(
        itemCount: groups.length,
        itemBuilder: (context, index) {
          final group = groups[index];
          final folder = group.key.directory!;
          return Tooltip(
            key: ValueKey(group.key),
            message: folder,
            child: CollectionTile.album(
              album: group,
              shareCover: shareCover,
              title: groupName(s, group),
              subtitle: group.title == null
                  ? p.windows.basename(folder)
                  : group.artist ?? p.windows.basename(folder),
              onOpen: (tile) => onOpen(tile, group),
            ),
          );
        },
      );
    }
    return SliverList.builder(
      itemCount: groups.length,
      itemBuilder: (context, index) {
        final group = groups[index];
        final name = groupName(s, group);
        final count = group.count == 0
            ? null
            : Text(
                s.groupCount(group.count),
                style: Theme.of(context).textTheme.bodySmall,
              );
        return Material(
          key: ValueKey(group.key),
          type: MaterialType.transparency,
          child: ListTile(
            shape: libraryItemShape,
            onTap: () => onOpen(context, group),
            leading: Icon(
              kind == LibrarySection.artists
                  ? Symbols.artist_rounded
                  : Symbols.piano_rounded,
            ),
            title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
            trailing: count,
          ),
        );
      },
    );
  }
}
