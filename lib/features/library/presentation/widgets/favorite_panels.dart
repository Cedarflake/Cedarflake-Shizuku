import 'dart:math' as math;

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
class FavoritePanels extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context);
    final reduced = reduceBrowseMotion(context);
    final duration = Duration(
      milliseconds: liked.fold<int>(0, (t, song) => t + (song.durationMs ?? 0)),
    );
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth - 6;
        final split = width < 510 ? .60 : .6466;
        final height = box.maxHeight;
        return TweenAnimationBuilder<double>(
          duration: reduced ? Duration.zero : Durations.medium4,
          curve: Easing.emphasizedDecelerate,
          tween: Tween(end: albums ? 1 - split : split),
          builder: (context, t, _) => Column(
            children: [
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final right in [false, true]) ...[
                      if (right) const SizedBox(width: 6),
                      SizedBox(
                        width: width * (right ? 1 - t : t),
                        child: _FavoritePanel(
                          albums: right,
                          active: albums == right,
                          title: right ? s.savedAlbums : s.likedSongs,
                          count: right
                              ? s.albumCount(saved.length)
                              : s.groupCount(liked.length),
                          detail: right
                              ? (savedSongs.isEmpty
                                    ? ''
                                    : s.groupCount(savedSongs.length))
                              : duration.inSeconds == 0
                              ? ''
                              : collectionDuration(s, duration),
                          covers: saved,
                          onSelect: () => onSelect(right),
                          menu: selection == null && albums == right
                              ? menu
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
          ),
        );
      },
    );
  }
}

class _FavoritePanel extends StatefulWidget {
  const _FavoritePanel({
    required this.albums,
    required this.active,
    required this.title,
    required this.count,
    required this.detail,
    required this.covers,
    required this.onSelect,
    required this.menu,
    required this.tracks,
    required this.selecting,
  });
  final bool albums, active, selecting;
  final String title, count, detail;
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
        final tiny = w < 236 && !selection;
        final inset = selection
            ? 16.0
            : tiny
            ? 14.0
            : right
            ? (w < 400 ? 30.0 : 42.0)
            : 22.0;
        final edge = tiny ? 32.0 : h * .42;
        final radius = BorderRadiusDirectional.horizontal(
          start: Radius.circular(right ? edge : 23),
          end: Radius.circular(right ? 23 : edge),
        );
        final caption =
            active && widget.detail.isNotEmpty && w >= scalable.scale(305)
            ? '${widget.count} · ${widget.detail}'
            : widget.count;
        final art = math.min(
          h *
              (tiny
                  ? .47
                  : right
                  ? .88
                  : 1.07),
          w * (right ? .45 : .50),
        );
        // The fan pivots near the bottom. Reserve the extra width of the
        // rotated covers at rest, so the title stays still on hover.
        final fan = right && widget.covers.length > 1;
        final end = tiny
            ? (w - art) / 2
            : math.max(w * .042, fan ? 12 + art * .11 : 8.0);
        final textSpace = tiny
            ? w - inset * 2
            : math.max(8.0, w - inset - end - art * (fan ? 1.16 : .96));
        final titleSize = (w * .076).clamp(17.0, active ? 30.0 : 22.0);
        final bottom = h < 144 ? 9.0 : 16.0;
        return Material(
          color: stock,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              PositionedDirectional(
                end: end,
                width: art,
                height: art,
                top: tiny ? h - art - 5 : (h - art) * .5,
                child: ExcludeSemantics(
                  child: TweenAnimationBuilder<double>(
                    duration: reduced ? Duration.zero : Durations.medium4,
                    tween: Tween(end: over ? 1.0 : 0.0),
                    curve: Curves.easeOutBack,
                    builder: (context, t, _) => right
                        ? _CoverFan(widget.covers, t)
                        : Transform.rotate(
                            angle: .28 - .13 * t,
                            child: Transform.scale(
                              scale: 1 + .06 * t,
                              child: const CustomPaint(painter: _Hearts()),
                            ),
                          ),
                  ),
                ),
              ),
              Material(
                type: MaterialType.transparency,
                child: Semantics(
                  selected: active,
                  button: true,
                  child: InkWell(
                    key: ValueKey(
                      right ? 'favorites-albums' : 'favorites-songs',
                    ),
                    onHover: (v) => setState(() => _hover = v),
                    onFocusChange: (v) => setState(() => _focus = v),
                    hoverColor: Colors.transparent,
                    focusColor: ink.withValues(alpha: .1),
                    onTap: widget.onSelect,
                    child: Padding(
                      padding: EdgeInsetsDirectional.only(
                        start: inset,
                        top: selection
                            ? 6
                            : h < 144
                            ? 12
                            : 18,
                        bottom: selection
                            ? 6
                            : tiny
                            ? art + 9
                            : bottom + 50,
                      ),
                      child: Align(
                        alignment: selection
                            ? AlignmentDirectional.centerStart
                            : AlignmentDirectional.topStart,
                        child: SizedBox(
                          width: textSpace,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: tiny
                                ? Alignment.center
                                : AlignmentDirectional.centerStart,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: tiny
                                  ? CrossAxisAlignment.center
                                  : CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.title,
                                  maxLines: 1,
                                  style: Theme.of(context).textTheme.titleLarge
                                      ?.copyWith(
                                        fontSize: titleSize,
                                        height: 1.2,
                                        color: ink,
                                        fontWeight: FontWeight.w700,
                                      ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  caption,
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.copyWith(
                                        color: ink.withValues(alpha: .88),
                                        height: 1.25,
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
              if (!selection && active && w >= inset + 141)
                PositionedDirectional(
                  start: inset,
                  end: 8,
                  bottom: bottom,
                  child: Row(
                    children: [
                      Flexible(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: math.max(
                              84,
                              math.min(206, w - art * .83 - inset - 56),
                            ),
                          ),
                          child: PrintedPlayback(
                            tone: tone,
                            tracks: widget.tracks,
                            origin: widget.title,
                            compact: w < 355,
                          ),
                        ),
                      ),
                      const SizedBox(width: 2),
                      IconButtonTheme(
                        data: IconButtonThemeData(
                          style: IconButton.styleFrom(foregroundColor: ink),
                        ),
                        child: widget.menu!,
                      ),
                    ],
                  ),
                )
              else if (!selection && !active && !tiny)
                PositionedDirectional(
                  start: inset,
                  bottom: bottom,
                  child: IgnorePointer(
                    child: AnimatedRotation(
                      turns: over ? .125 : 0,
                      duration: reduced ? Duration.zero : Durations.medium1,
                      // Reverse the two colors together so the arrow retains
                      // contrast throughout its turn.
                      child: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: over ? ink : ink.withValues(alpha: .11),
                        ),
                        child: Icon(
                          Symbols.north_east_rounded,
                          size: 20,
                          color: over ? stock : ink,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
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
