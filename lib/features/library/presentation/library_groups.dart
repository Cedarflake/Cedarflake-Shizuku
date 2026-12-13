import 'dart:io';

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../../app/presentation/action_menu_button.dart';
import '../../../app/presentation/explorer_actions.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/library_browse.dart';
import 'collection_header.dart';
import 'library_item_shape.dart';

class GroupSliver extends StatelessWidget {
  const GroupSliver({required this.groups, required this.onOpen, super.key});
  final List<LibraryGroup> groups;
  final ValueChanged<LibraryGroup> onOpen;

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context);
    if (groups.first.key.section == LibrarySection.albums) {
      final theme = Theme.of(context);
      final scale = MediaQuery.textScalerOf(context);
      double line(TextStyle style) =>
          scale.scale(style.fontSize!) * (style.height ?? 1.3);
      final labelHeight =
          line(theme.textTheme.titleSmall!) +
          line(theme.textTheme.bodySmall!) +
          20;
      return SliverLayoutBuilder(
        builder: (context, box) {
          const gap = 14.0;
          final maxSide = (box.viewportMainAxisExtent - labelHeight - 6).clamp(
            124.0,
            204.0,
          );
          final columns = ((box.crossAxisExtent + gap) / (maxSide + gap))
              .ceil()
              .clamp(1, 1000);
          final side = (box.crossAxisExtent + gap) / columns - gap;
          return SliverGrid.builder(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              crossAxisSpacing: gap,
              mainAxisSpacing: gap,
              mainAxisExtent: side + labelHeight,
            ),
            itemCount: groups.length,
            itemBuilder: (context, index) => _Album(
              group: groups[index],
              onTap: () => onOpen(groups[index]),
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
        final folder = group.key.directory;
        final count = group.count == 0
            ? null
            : Text(
                s.groupCount(group.count),
                style: Theme.of(context).textTheme.bodySmall,
              );
        final colors = Theme.of(context).colorScheme;
        return Card.filled(
          key: ValueKey(group.key),
          margin: EdgeInsets.zero,
          color: colors.surfaceContainerLow,
          shape: libraryItemShape(index, groups.length),
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            onTap: () => onOpen(group),
            leading: Icon(switch (group.key.section) {
              LibrarySection.artists => Symbols.artist_rounded,
              LibrarySection.genres => Symbols.piano_rounded,
              _ =>
                group.unavailable
                    ? Symbols.folder_off_rounded
                    : Symbols.folder_rounded,
            }),
            title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: group.key.directory == null
                ? null
                : Text(
                    group.key.directory!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
            trailing: folder == null
                ? count
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (count != null) ...[count, const SizedBox(width: 12)],
                      ActionMenuButton(
                        key: ValueKey('folder-menu-$folder'),
                        tooltip: s.sourceActions,
                        children: [
                          ExplorerActions.item(context, folder, folder: true),
                        ],
                      ),
                    ],
                  ),
          ),
        );
      },
    );
  }
}

class _Album extends StatelessWidget {
  const _Album({required this.group, required this.onTap});
  final LibraryGroup group;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final path = group.artwork;
    final folder = group.key.directory!;
    final title = groupName(s, group);
    final fallback = ColoredBox(
      color: theme.colorScheme.surfaceContainerHighest,
      child: Center(
        child: Icon(
          Symbols.album_rounded,
          size: 42,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
    return Tooltip(
      message: folder,
      child: Card.filled(
        key: ValueKey(group.key),
        clipBehavior: Clip.antiAlias,
        color: theme.colorScheme.surfaceContainerLow,
        margin: EdgeInsets.zero,
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(
                aspectRatio: 1,
                child: path == null
                    ? fallback
                    : Image.file(
                        File(path),
                        cacheWidth: 320,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => fallback,
                      ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                    Text(
                      group.title == null
                          ? p.windows.basename(folder)
                          : group.artist ?? p.windows.basename(folder),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
