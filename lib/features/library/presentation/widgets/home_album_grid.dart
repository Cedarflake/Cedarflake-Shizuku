import 'package:material_ui/material_ui.dart';

import '../../../../app/presentation/track_list_physics.dart';
import '../motion/collection_grid_motion.dart';
import 'collection_tile.dart';

class HomeAlbumGrid extends StatelessWidget {
  const HomeAlbumGrid({required this.tiles, required this.split, super.key});

  final SliverChildDelegate tiles;
  final double split;

  @override
  Widget build(BuildContext context) {
    final label = Theme.of(context).textTheme.titleSmall!;
    final line =
        MediaQuery.textScalerOf(context).scale(label.fontSize!) *
        (label.height ?? 1.3);
    final caption = 8 + line.ceilToDouble();
    return CustomScrollView(
      key: const PageStorageKey('home-added'),
      primary: false,
      physics: GalleryScrollPhysics(),
      scrollCacheExtent: TrackListPhysics.cacheExtent,
      slivers: [
        SliverLayoutBuilder(
          builder: (context, box) {
            const gap = CollectionTile.gap;
            final available = box.crossAxisExtent + gap;
            double rowHeight(num columns) =>
                available / columns - gap + caption;

            // Prefer two columns in the compact tab. Add columns in a short
            // viewport so the first row includes the album titles.
            var target = split == 1
                ? (available ~/ (160 + gap)).clamp(2, 4)
                : 2;
            while (target < 4 &&
                rowHeight(target) > box.viewportMainAxisExtent) {
              target++;
            }

            return ReflowingGrid(
              width: box.crossAxisExtent,
              columns: target,
              gap: gap,
              heightForWidth: (side) => side + caption,
              tiles: tiles,
            );
          },
        ),
      ],
    );
  }
}
