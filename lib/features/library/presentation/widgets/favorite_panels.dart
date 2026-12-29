import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/presentation/afterglow.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/library_browse.dart';
import '../../domain/library_snapshot.dart';
import '../library_labels.dart';
import '../motion/browse_motion.dart';
import 'collection_artwork.dart';
import 'printed_playback.dart';

/// The two panels share the available width. Resizing or changing selection
/// re-targets one tween so their edges never overlap.
class FavoritePanels extends StatefulWidget {
  const FavoritePanels({
    required this.albums,
    required this.liked,
    required this.saved,
    required this.savedSongs,
    required this.onSelect,
    required this.menu,
    this.selection,
    super.key,
  });
  final bool albums;
  final List<TrackSummary> liked;
  final List<LibraryGroup> saved;
  final List<TrackSummary> savedSongs;
  final ValueChanged<bool> onSelect;
  final Widget menu;
  final Widget? selection;

  @override
  State<FavoritePanels> createState() => _FavoritePanelsState();
}

class _FavoritePanelsState extends State<FavoritePanels> {
  bool? _inline;

  @override
  Widget build(BuildContext context) {
    final FavoritePanels(:albums, :liked, :saved, :savedSongs, :selection) =
        widget;
    final s = AppLocalizations.of(context);
    final reduced = reduceBrowseMotion(context);
    final titleStyle = Theme.of(context).textTheme.titleLarge!
        .copyWith(fontSize: 22, height: 1.2, fontWeight: FontWeight.w700);
    final countStyle = Theme.of(context).textTheme.bodyMedium!
        .copyWith(height: 1.25);
    final duration = Duration(
      milliseconds: liked.fold<int>(0, (t, song) => t + (song.durationMs ?? 0)),
    );
    // Resolve localized text once, outside the panel animation.
    double measure(String text, TextStyle style) => TextPainter.computeWidth(
      text: TextSpan(text: text, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.localeOf(context),
    ).ceilToDouble();
    _PanelLabel label(String title, String count, String detail) {
      final caption = detail.isEmpty ? count : '$count · $detail';
      return (
        title: title,
        titleWidth: measure(title, titleStyle),
        count: count,
        caption: caption,
        captionWidth: detail.isEmpty ? 0.0 : measure(caption, countStyle),
      );
    }

    final songs = label(
      s.likedSongs,
      s.groupCount(liked.length),
      duration.inSeconds == 0 ? '' : collectionDuration(s, duration),
    );
    final records = label(
      s.savedAlbums,
      s.albumCount(saved.length),
      savedSongs.isEmpty ? '' : s.groupCount(savedSongs.length),
    );
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth - 6;
        final split = lerpDouble(
          .60,
          .6466,
          ((width - 460) / 100).clamp(0, 1),
        )!;
        final height = box.maxHeight;
        // Use the resting width of the smaller panel, independent of which
        // panel is expanding. Leave room for small reversals during a resize.
        final narrow = width * (1 - split);
        final inline = _inline =
            narrow >=
            switch (_inline) {
              true => 232,
              false => 248,
              null => 240,
            };
        final target = Offset(albums ? 1 : 0, inline ? 1 : 0);
        return TweenAnimationBuilder<Offset>(
          duration: reduced ? Duration.zero : Durations.medium4,
          curve: Easing.standard,
          tween: Tween(end: target),
          builder: (context, value, _) {
            final layout = reduced ? target : value;
            final t = layout.dx;
            return Column(
              children: [
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final right in [false, true]) ...[
                        if (right) const SizedBox(width: 6),
                        SizedBox(
                          width:
                              width *
                              lerpDouble(1 - split, split, right ? t : 1 - t)!,
                          child: _FavoritePanel(
                            albums: right,
                            active: albums == right,
                            progress: right ? t : 1 - t,
                            sideBySide: layout.dy,
                            expandedWidth: width * split,
                            label: right ? records : songs,
                            titleStyle: titleStyle,
                            countStyle: countStyle,
                            covers: saved,
                            onSelect: () => widget.onSelect(right),
                            menu: selection == null && albums == right
                                ? widget.menu
                                : null,
                            tracks: right ? savedSongs : liked,
                            selecting: selection != null,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (selection case final toolbar?) ...[
                  const SizedBox(height: 6),
                  SizedBox(height: math.min(height, 56), child: toolbar),
                ],
              ],
            );
          },
        );
      },
    );
  }
}

typedef _PanelLabel = ({
  String title,
  double titleWidth,
  String count,
  String caption,
  double captionWidth,
});

class _FavoritePanel extends StatefulWidget {
  const _FavoritePanel({
    required this.albums,
    required this.active,
    required this.progress,
    required this.sideBySide,
    required this.expandedWidth,
    required this.label,
    required this.titleStyle,
    required this.countStyle,
    required this.covers,
    required this.onSelect,
    required this.menu,
    required this.tracks,
    required this.selecting,
  });
  final bool albums, active, selecting;
  final double progress, sideBySide, expandedWidth;
  final _PanelLabel label;
  final TextStyle titleStyle, countStyle;
  final List<LibraryGroup> covers;
  final List<TrackSummary> tracks;
  final VoidCallback onSelect;
  final Widget? menu;
  @override
  State<_FavoritePanel> createState() => _FavoritePanelState();
}

class _FavoritePanelState extends State<_FavoritePanel> {
  bool _hover = false;
  bool _focus = false;

  @override
  Widget build(BuildContext context) {
    final right = widget.albums;
    final tone = right ? AfterglowTone.iris : AfterglowTone.berry;
    final ink = tone.ink;
    final active = widget.active;
    final selection = widget.selecting;
    final reduced = reduceBrowseMotion(context);
    final stock = tone.surface(context);
    final scalable = MediaQuery.textScalerOf(context);
    final over = _hover || _focus;
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth, h = box.maxHeight;
        double leading(double width) {
          final room = ((width - 214) / 44).clamp(0.0, 1.0);
          final full = right
              ? 30 + 12 * ((width - 360) / 80).clamp(0.0, 1.0)
              : 22.0;
          return lerpDouble(14, full, room)!;
        }

        final inset = selection ? 16.0 : leading(w);
        final sideBySide = selection ? 1.0 : widget.sideBySide;
        final edge = lerpDouble(
          32,
          h * .42,
          math.max(sideBySide, widget.progress),
        )!;
        final radius = BorderRadiusDirectional.horizontal(
          start: Radius.circular(right ? edge : 23),
          end: Radius.circular(right ? 23 : edge),
        );
        final top = selection
            ? 6.0
            : h < 144
            ? 12.0
            : 18.0;
        final bottom = h < 144 ? 9.0 : 16.0;
        final titleSize = (w * .076).clamp(17.0, 22 + widget.progress * 8);
        final fan = right && widget.covers.length > 1;
        final reach = fan ? 1.16 : .96;
        double artSize(double width, double layout) => math.min(
          h * lerpDouble(.47, right ? .88 : 1.07, layout)!,
          width * (right ? .45 : .50),
        );
        double trailing(double width, double side) =>
            math.max(width * .042, fan ? 12 + side * .11 : 8.0);

        // Reserve the same space for the fan at rest and at full hover.
        // Keep the label decision stable while the panel is expanding.
        const minButtons = 84.0;
        const menuSpace = 56.0;
        final wide = widget.expandedWidth;
        final expandedArt = artSize(wide, 1);
        final maxButtons =
            (wide -
                    leading(wide) -
                    trailing(wide, expandedArt) -
                    expandedArt * reach -
                    menuSpace)
                .clamp(minButtons, 206.0);
        final side = artSize(w, sideBySide);
        final margin = trailing(w, side);
        final controls = selection
            ? 0.0
            : lerpDouble(44, minButtons + menuSpace, widget.progress)!;
        final maxArt = ((w - inset - margin - controls) / reach).clamp(
          0.0,
          side,
        );

        // Let the illustration move below the label when the two no longer
        // fit side by side. Its hover rotation never changes the text bounds.
        final titleWidth =
            widget.label.titleWidth * titleSize / widget.titleStyle.fontSize!;
        final beside = ((w - inset - margin - titleWidth) / reach).clamp(
          0.0,
          maxArt,
        );
        final labelHeight =
            scalable.scale(titleSize) * 1.2 +
            4 +
            scalable.scale(widget.countStyle.fontSize!) *
                widget.countStyle.height!;
        final below = selection
            ? 0.0
            : (h - top - labelHeight - 10).clamp(0.0, maxArt);
        final art = lerpDouble(below, math.max(beside, below), sideBySide)!;
        final lift = selection
            ? 1.0
            : sideBySide * ((beside - below) / 32).clamp(0.0, 1.0);
        final textSpace = lerpDouble(
          w - inset * 2,
          math.max(8.0, w - inset - margin - beside * reach),
          sideBySide,
        )!;
        const labelAlignment = AlignmentDirectional.centerStart;
        final caption =
            widget.progress >= .5 &&
                w >= scalable.scale(305) &&
                textSpace >= widget.label.captionWidth
            ? widget.label.caption
            : widget.label.count;
        return Material(
          color: stock,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: MouseRegion(
            onEnter: (_) => setState(() => _hover = true),
            onExit: (_) => setState(() => _hover = false),
            child: TweenAnimationBuilder<double>(
              duration: reduced ? Duration.zero : Durations.medium3,
              curve: Curves.easeInOut,
              tween: Tween(end: over ? 1.0 : 0.0),
              child: Material(
                type: MaterialType.transparency,
                child: Semantics(
                  selected: active,
                  button: true,
                  child: InkWell(
                    key: ValueKey(
                      right ? 'favorites-albums' : 'favorites-songs',
                    ),
                    onFocusChange: (v) => setState(() => _focus = v),
                    hoverColor: Colors.transparent,
                    focusColor: ink.withValues(alpha: .1),
                    onTap: widget.onSelect,
                    child: Padding(
                      padding: EdgeInsetsDirectional.only(
                        start: inset,
                        top: top,
                        bottom: selection
                            ? 6
                            : lerpDouble(art + 9, bottom + 50, sideBySide)!,
                      ),
                      child: Align(
                        alignment: selection
                            ? AlignmentDirectional.centerStart
                            : AlignmentDirectional.topStart,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.topStart,
                          child: SizedBox(
                            width: textSpace,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: labelAlignment,
                                  child: Text(
                                    widget.label.title,
                                    maxLines: 1,
                                    style: widget.titleStyle.copyWith(
                                      fontSize: titleSize,
                                      color: ink,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Align(
                                  alignment: labelAlignment,
                                  child: Text(
                                    caption,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: widget.countStyle.copyWith(
                                      color: ink.withValues(alpha: .88),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              builder: (context, value, label) {
                final t = reduced ? (over ? 1.0 : 0.0) : value;
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    if (art > 0)
                      PositionedDirectional(
                        end: margin,
                        width: art,
                        height: art,
                        top: lerpDouble(h - art - 5, (h - art) * .5, lift),
                        child: ExcludeSemantics(
                          child: right
                              ? _CoverFan(widget.covers, t)
                              : Transform.rotate(
                                  angle: .28 - .13 * t,
                                  child: Transform.scale(
                                    scale: 1 + .06 * t,
                                    child: const CustomPaint(
                                      painter: _Hearts(),
                                    ),
                                  ),
                                ),
                        ),
                      ),
                    label!,
                    if (!selection)
                      PositionedDirectional(
                        start: inset,
                        end: 8,
                        bottom: bottom - 5 * (1 - widget.progress),
                        child: _PanelActions(
                          hover: t,
                          maxWidth: maxButtons,
                          compact: wide < 355,
                          tone: tone,
                          panel: widget,
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }
}

class _PanelActions extends StatelessWidget {
  const _PanelActions({
    required this.hover,
    required this.maxWidth,
    required this.compact,
    required this.tone,
    required this.panel,
  });

  final bool compact;
  final double hover, maxWidth;
  final AfterglowTone tone;
  final _FavoritePanel panel;

  @override
  Widget build(BuildContext context) {
    final progress = panel.progress;
    final active = panel.active;
    final menu = const Interval(
      .52,
      1,
      curve: Easing.standard,
    ).transform(progress);
    return IgnorePointer(
      ignoring: !active,
      child: ExcludeFocus(
        excluding: !active,
        child: ExcludeSemantics(
          excluding: !active,
          child: SizedBox(
            height: 48,
            child: Row(
              children: [
                Flexible(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: maxWidth),
                    child: PrintedPlayback(
                      tone: tone,
                      tracks: panel.tracks,
                      origin: panel.label.title,
                      source: panel.albums
                          ? LibrarySources.savedAlbums
                          : LibrarySources.liked,
                      compact: compact,
                      disclosure: (
                        progress: progress,
                        hover: hover,
                        active: active,
                      ),
                    ),
                  ),
                ),
                if (menu > 0) ...[
                  const SizedBox(width: 2),
                  Transform.scale(
                    scale: menu,
                    child: IconButtonTheme(
                      data: IconButtonThemeData(
                        style: IconButton.styleFrom(foregroundColor: tone.ink),
                      ),
                      child:
                          panel.menu ??
                          SizedBox.square(
                            dimension: 48,
                            child: Icon(
                              Symbols.more_vert_rounded,
                              color: tone.ink,
                            ),
                          ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Hearts extends CustomPainter {
  const _Hearts();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 222, size.height / 222);
    final heart = MaterialShapeBorder(shape: MaterialShapes.heart);
    final brush = Paint();
    for (final (side, color) in [
      (180.0, const Color(0xffc12056)),
      (142.0, const Color(0xffff6177)),
      (103.0, const Color(0xff8d153e)),
      (70.0, const Color(0xffff96b5)),
      (42.0, const Color(0xffffecb3)),
    ]) {
      canvas.drawPath(
        heart.getOuterPath(
          Rect.fromCenter(
            center: Offset(111, 111 - (180 - side) * .044),
            width: side,
            height: side,
          ),
        ),
        brush..color = color,
      );
    }
    paintGlint(canvas, const Offset(49, 104), 19, const Color(0xfffff7cd));
    paintGlint(canvas, const Offset(173, 60), 17, const Color(0xfffff7cd));
    paintGlint(canvas, const Offset(164, 158), 14, const Color(0xffb31950));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Hearts oldDelegate) => false;
}

class _CoverFan extends StatelessWidget {
  const _CoverFan(this.covers, this.spread);
  final List<LibraryGroup> covers;
  final double spread;
  @override
  Widget build(BuildContext context) {
    if (covers.isEmpty) {
      return Center(
        child: FractionallySizedBox(
          widthFactor: .75,
          heightFactor: .75,
          child: DecoratedBox(
            decoration: ShapeDecoration(
              color: AfterglowTone.iris.ink,
              shape: MaterialShapeBorder(shape: MaterialShapes.cookie12Sided),
            ),
            child: const Center(
              child: FractionallySizedBox(
                widthFactor: .58,
                heightFactor: .58,
                child: FittedBox(
                  child: Icon(Symbols.album_rounded, color: Color(0xffffe4a3)),
                ),
              ),
            ),
          ),
        ),
      );
    }
    final count = math.min(3, covers.length);
    return Stack(
      alignment: Alignment.center,
      children: [
        for (var i = count - 1; i >= 0; i--)
          FractionallySizedBox(
            widthFactor: count > 2 ? .59 : .64,
            heightFactor: count > 2 ? .59 : .64,
            child: Transform.rotate(
              angle:
                  (i - (count - 1) * .5) * (.25 + spread * .07) - .06 * spread,
              alignment: const Alignment(0, .8),
              child: FractionalTranslation(
                translation: Offset(
                  (i - (count - 1) * .5) * (.21 + spread * .04),
                  0,
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(11),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x46281445),
                        blurRadius: 12,
                        offset: Offset(0, 3),
                      ),
                      BoxShadow(color: Color(0xffece3ff), spreadRadius: 1.5),
                    ],
                  ),
                  child: CollectionArtwork(
                    path: covers[i].artwork,
                    radius: 10,
                    cacheWidth: 180,
                    placeholder: Symbols.album_rounded,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
