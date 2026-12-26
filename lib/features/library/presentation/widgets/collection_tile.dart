import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/presentation/action_menu_button.dart';
import '../../domain/library_browse.dart';
import 'collection_artwork.dart';

/// The caption leaves space for either two lines or a row of folder actions.
class CollectionGrid extends StatelessWidget {
  const CollectionGrid({
    required this.itemCount,
    required this.itemBuilder,
    this.withActions = false,
    super.key,
  });
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final bool withActions;

  @override
  Widget build(BuildContext context) {
    final styles = Theme.of(context).textTheme;
    final scale = MediaQuery.textScalerOf(context);
    double line(TextStyle style) =>
        scale.scale(style.fontSize!) * (style.height ?? 1.3);
    final title = line(styles.titleSmall!);
    final labels = withActions
        ? title.clamp(ActionMenuButton.extent, double.infinity)
        : title + line(styles.bodySmall!) + 12;
    final tiles = SliverChildBuilderDelegate(
      itemBuilder,
      childCount: itemCount,
    );
    return SliverLayoutBuilder(
      builder: (context, box) {
        const gap = CollectionTile.gap;
        final maxSide = (box.viewportMainAxisExtent - labels).clamp(
          124.0,
          200.0,
        );
        final available = box.crossAxisExtent + gap;
        // Keep space for the name beside both source actions.
        const minWidth = 168.0;
        final limit = withActions
            ? (available ~/ (minWidth + gap)).clamp(1, 1000)
            : 1000;
        final columns = (available / (maxSide + gap)).ceil().clamp(1, limit);
        final side = (box.crossAxisExtent + gap) / columns - gap;
        return SliverGrid(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: gap,
            mainAxisSpacing: gap,
            mainAxisExtent: side + labels,
          ),
          delegate: tiles,
        );
      },
    );
  }
}

class CollectionTile extends StatelessWidget {
  const CollectionTile({
    required this.artwork,
    required this.title,
    required this.onOpen,
    this.subtitle,
    this.heroTag,
    this.trailing,
    this.unavailable = false,
    super.key,
  });

  CollectionTile.album({
    required LibraryGroup album,
    required this.title,
    required this.onOpen,
    this.subtitle,
    bool shareCover = true,
    super.key,
  }) : trailing = null,
       unavailable = false,
       heroTag = shareCover ? album.key : null,
       artwork = CollectionArtwork(
         path: album.artwork,
         radius: coverRadius,
         placeholder: Symbols.album_rounded,
       );

  static const gap = 4.0;
  static const radius = 20.0;
  static const coverRadius = 14.0;
  final Widget artwork;
  final String title;
  final String? subtitle;
  final Object? heroTag;
  final Widget? trailing;
  final bool unavailable;
  final ValueChanged<BuildContext> onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final caption = Text(
      title,
      style: unavailable
          ? theme.textTheme.titleSmall?.copyWith(color: theme.disabledColor)
          : theme.textTheme.titleSmall,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    // Paint ink inside the scroll viewport, below its pinned header.
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: () => onOpen(context),
        borderRadius: BorderRadius.circular(radius),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (heroTag case final tag?)
                // Keep the flight placeholder square even if the grid resizes.
                AspectRatio(
                  aspectRatio: 1,
                  child: Hero(
                    tag: tag,
                    curve: Curves.easeInOutCubicEmphasized,
                    child: artwork,
                  ),
                )
              else if (unavailable)
                Opacity(opacity: .5, child: artwork)
              else
                artwork,
              if (trailing == null) const SizedBox(height: 8),
              if (trailing case final actions?)
                Row(
                  children: [
                    Expanded(child: caption),
                    actions,
                  ],
                )
              else
                caption,
              if (subtitle case final caption?) ...[
                const SizedBox(height: 2),
                Text(
                  caption,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class FolderTile extends StatelessWidget {
  const FolderTile({
    required this.group,
    required this.actions,
    required this.onOpen,
    this.status,
    super.key,
  });

  final LibraryGroup group;
  final Widget actions;
  final VoidCallback onOpen;
  final String? status;

  IconData _placeholder(int index) {
    if (group.unavailable) return Symbols.folder_off_rounded;
    final slot = index - group.folderCovers.length;
    if (group.hasDirectSongs && (!group.hasSubfolders || slot.isEven)) {
      return Symbols.music_note_rounded;
    }
    return Symbols.folder_rounded;
  }

  @override
  Widget build(BuildContext context) => Tooltip(
    message: group.key.directory!,
    child: CollectionTile(
      title: group.title!,
      unavailable: group.unavailable,
      artwork: Semantics(
        label: status,
        child: CoverMosaic(
          paths: group.folderCovers,
          radius: CollectionTile.coverRadius,
          placeholder: _placeholder,
        ),
      ),
      trailing: actions,
      onOpen: (_) => onOpen(),
    ),
  );
}
