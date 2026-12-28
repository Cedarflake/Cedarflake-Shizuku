import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/presentation/action_menu_button.dart';
import '../../../../app/presentation/afterglow.dart';
import '../../domain/library_browse.dart';
import '../motion/browse_motion.dart';
import '../motion/collection_grid_motion.dart';
import 'collection_artwork.dart';

enum CollectionGridStyle {
  album(96),
  savedAlbum(144),
  folder(168);

  const CollectionGridStyle(this.minimumWidth);
  final double minimumWidth;
}

class CollectionGrid extends StatelessWidget {
  const CollectionGrid({
    required this.itemCount,
    required this.itemBuilder,
    this.style = CollectionGridStyle.album,
    this.preferredSide,
    super.key,
  });
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final CollectionGridStyle style;
  final double? preferredSide;

  @override
  Widget build(BuildContext context) {
    final styles = Theme.of(context).textTheme;
    final scale = MediaQuery.textScalerOf(context);
    double line(TextStyle style) =>
        (scale.scale(style.fontSize!) * (style.height ?? 1.3)).ceilToDouble();
    final title = line(styles.titleSmall!);
    final labels = style == CollectionGridStyle.folder
        ? title.clamp(ActionMenuButton.extent, double.infinity)
        : (title + line(styles.bodySmall!) + 12).clamp(
            ActionMenuButton.extent,
            double.infinity,
          );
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
        // Leave room for a name alongside the folder actions or album heart.
        final limit = (available ~/ (style.minimumWidth + gap)).clamp(1, 1000);
        final columns = preferredSide != null
            ? (available / (preferredSide! + gap)).round().clamp(1, limit)
            : (available / (maxSide + gap)).ceil().clamp(1, limit);
        return ReflowingGrid(
          width: box.crossAxisExtent,
          columns: columns,
          gap: gap,
          minimumWidth: style.minimumWidth,
          heightForWidth: (side) => style == CollectionGridStyle.savedAlbum
              ? side.clamp(0.0, maxSide) + labels
              : side + labels,
          tiles: tiles,
        );
      },
    );
  }
}

class CollectionTile extends StatefulWidget {
  const CollectionTile({
    required this.artwork,
    required this.title,
    required this.onOpen,
    this.subtitle,
    this.heroTag,
    this.tooltip,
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
    this.trailing,
    super.key,
  }) : unavailable = false,
       tooltip = null,
       heroTag = shareCover ? album.key : null,
       artwork = CollectionArtwork(
         path: album.artwork,
         radius: coverRadius,
         placeholder: Symbols.album_rounded,
       );

  static const gap = 4.0;
  static const radius = 20.0;
  static const coverRadius = 18.0;
  final Widget artwork;
  final String title;
  final String? subtitle;
  final Object? heroTag;
  final String? tooltip;
  final Widget? trailing;
  final bool unavailable;
  final ValueChanged<BuildContext> onOpen;

  @override
  State<CollectionTile> createState() => _CollectionTileState();
}

class _CollectionTileState extends State<CollectionTile> {
  bool _hover = false;
  bool _focus = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final CollectionTile(
      :title,
      :subtitle,
      :unavailable,
      :heroTag,
      :trailing,
      :onOpen,
    ) = widget;
    final raised = _hover || _focus;
    final reduced = reduceBrowseMotion(context);
    final time = reduced ? Duration.zero : Durations.medium2;
    // Put the hover transform outside the Hero so its departure bounds
    // include the scale or translation the user actually clicked.
    final cover = heroTag == null
        ? widget.artwork
        : AspectRatio(
            aspectRatio: 1,
            child: Hero(
              tag: heroTag,
              curve: Curves.easeInOutCubicEmphasized,
              child: widget.artwork,
            ),
          );
    final artwork = trailing != null && subtitle == null
        ? AnimatedSlide(
            duration: time,
            curve: Easing.standard,
            offset: raised ? const Offset(0, -.022) : Offset.zero,
            child: cover,
          )
        : AnimatedScale(
            scale: raised ? 1.035 : 1,
            curve: Easing.standard,
            duration: time,
            child: cover,
          );
    // Keep the path hint outside the action buttons. Otherwise it reappears
    // over their open menu and intercepts the first Escape.
    Widget withHint(Widget child, {bool decorative = false}) {
      final hint = widget.tooltip;
      return hint == null
          ? child
          : Tooltip(
              message: hint,
              excludeFromSemantics: decorative,
              child: child,
            );
    }

    final caption = withHint(
      Text(
        title,
        style: unavailable
            ? theme.textTheme.titleSmall?.copyWith(color: theme.disabledColor)
            : theme.textTheme.titleSmall,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      decorative: true,
    );
    // Paint ink inside the scroll viewport, below its pinned header.
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: () => onOpen(context),
        onHover: (value) => setState(() => _hover = value),
        onFocusChange: (value) => setState(() => _focus = value),
        borderRadius: BorderRadius.circular(CollectionTile.radius),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (trailing != null && subtitle != null)
                Flexible(child: Center(child: withHint(artwork)))
              else
                withHint(
                  unavailable ? Opacity(opacity: .5, child: artwork) : artwork,
                ),
              if (trailing == null || subtitle != null)
                const SizedBox(height: 8),
              if (trailing case final actions?)
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          caption,
                          if (subtitle != null) _subtitle(theme, subtitle),
                        ],
                      ),
                    ),
                    actions,
                  ],
                )
              else ...[
                caption,
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  _subtitle(theme, subtitle),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _subtitle(ThemeData theme, String caption) => Text(
    caption,
    style: theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    ),
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
  );
}

class FolderTile extends StatelessWidget {
  const FolderTile({
    required this.group,
    required this.index,
    required this.actions,
    required this.onOpen,
    this.status,
    super.key,
  });

  final LibraryGroup group;
  final int index;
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
  Widget build(BuildContext context) => CollectionTile(
    tooltip: group.key.directory!,
    title: group.title!,
    unavailable: group.unavailable,
    artwork: Semantics(
      label: status,
      child: _FolderCover(
        tone: AfterglowTone.values[index % 4],
        paths: group.folderCovers,
        placeholder: _placeholder,
      ),
    ),
    trailing: actions,
    onOpen: (_) => onOpen(),
  );
}

class _FolderCover extends StatelessWidget {
  const _FolderCover({
    required this.tone,
    required this.paths,
    required this.placeholder,
  });
  final AfterglowTone tone;
  final List<String> paths;
  final IconData Function(int) placeholder;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final stock = tone.surface(context);
    return AspectRatio(
      aspectRatio: 1,
      child: LayoutBuilder(
        builder: (context, box) {
          final side = box.maxWidth;
          return Stack(
            children: [
              PositionedDirectional(
                start: 0,
                top: side * .02,
                height: side * .20,
                width: side * .62,
                child: CustomPaint(
                  painter: _FolderTab(Color.lerp(stock, tone.ink, .18)!),
                ),
              ),
              Positioned.fill(
                top: side * .13,
                bottom: side * .02,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: stock,
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(9),
                      topRight: Radius.circular(17),
                      bottomLeft: Radius.circular(17),
                      bottomRight: Radius.circular(17),
                    ),
                  ),
                  child: Padding(
                    padding: EdgeInsets.all(side * .05),
                    child: Theme(
                      data: theme.copyWith(
                        colorScheme: theme.colorScheme.copyWith(
                          surfaceContainerHighest: Color.lerp(
                            stock,
                            Colors.white,
                            .27,
                          ),
                          onSurfaceVariant: tone.ink,
                        ),
                      ),
                      child: CoverMosaic(
                        paths: paths,
                        radius: 11,
                        placeholder: placeholder,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _FolderTab extends CustomPainter {
  const _FolderTab(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Size(:width, :height) = size;
    final radius = height * .38;
    final tab = Path()
      ..moveTo(0, height)
      ..lineTo(0, radius)
      ..quadraticBezierTo(0, 0, radius, 0)
      ..lineTo(width - height, 0)
      ..quadraticBezierTo(
        width - height * .45,
        0,
        width - height * .25,
        height * .44,
      )
      ..lineTo(width, height)
      ..close();
    canvas.drawPath(tab, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_FolderTab oldDelegate) => oldDelegate.color != color;
}
