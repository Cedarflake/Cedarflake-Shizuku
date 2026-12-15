import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/library_browse.dart';
import 'collection_artwork.dart';

/// Albums and playlists use identical column, cover and caption geometry.
class CollectionGrid extends StatelessWidget {
  const CollectionGrid({
    required this.itemCount,
    required this.itemBuilder,
    super.key,
  });
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;

  @override
  Widget build(BuildContext context) {
    final styles = Theme.of(context).textTheme;
    final scale = MediaQuery.textScalerOf(context);
    double line(TextStyle style) =>
        scale.scale(style.fontSize!) * (style.height ?? 1.3);
    final labels = line(styles.titleSmall!) + line(styles.bodySmall!) + 12;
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
        final columns = ((box.crossAxisExtent + gap) / (maxSide + gap))
            .ceil()
            .clamp(1, 1000);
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
    super.key,
  });

  CollectionTile.album({
    required LibraryGroup album,
    required this.title,
    required this.onOpen,
    this.subtitle,
    bool shareCover = true,
    super.key,
  }) : heroTag = shareCover ? album.key : null,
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
  final ValueChanged<BuildContext> onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: () => onOpen(context),
      borderRadius: BorderRadius.circular(radius),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (heroTag case final tag?)
              Hero(
                tag: tag,
                curve: Curves.easeInOutCubicEmphasized,
                child: artwork,
              )
            else
              artwork,
            const SizedBox(height: 8),
            Text(
              title,
              style: theme.textTheme.titleSmall,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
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
    );
  }
}
