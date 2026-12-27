import 'dart:math' as math;

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/presentation/afterglow.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/library_browse.dart';
import '../library_labels.dart';
import '../motion/browse_motion.dart';
import '../motion/collection_grid_motion.dart';

/// Derive the artwork from the tag, so sorting, filtering and the breadcrumb
/// all keep the same mark. No audio classification or tag rewriting is involved.
int _variant(String? tag) {
  var value = 0;
  if (tag != null) {
    for (final unit in tag.toLowerCase().codeUnits) {
      value = (31 * value + unit) & 0x7fffffff;
    }
  }
  return value;
}

typedef _Print = ({_Motif motif, AfterglowTone tone});

enum _Motif {
  flower(AfterglowTone.berry, Color(0xfffff7a8)),
  bars(AfterglowTone.blue, Color(0xffe4ff74)),
  hills(AfterglowTone.sea, Color(0xfffbffb9)),
  bolt(AfterglowTone.melon, Color(0xfffdf3b5)),
  keys(AfterglowTone.iris, Color(0xfff8f7ff)),
  rings(AfterglowTone.citrus, Color(0xffffefca));

  const _Motif(this.tone, this.shine);
  final AfterglowTone tone;
  final Color shine;

  static _Print forTag(String? tag) {
    final name = tag?.toLowerCase().trim();
    final motif = switch (name) {
      'pop' || '流行' || 'ポップ' || 'j-pop' || 'k-pop' => flower,
      'electronic' || 'edm' || '电子' || '电子音乐' || 'エレクトロニック' => bars,
      'ambient' || '氛围' || '环境' || 'アンビエント' => hills,
      'rock' || '摇滚' || 'ロック' => bolt,
      'piano' || '钢琴' || 'ピアノ' => keys,
      'classical' || '古典' || '古典音乐' || 'クラシック' => rings,
      _ => null,
    };
    if (motif != null) return (motif: motif, tone: motif.tone);
    // Unrecognized tags can share a drawing without also sharing its palette.
    final id = _variant(name);
    return (
      motif: values[id % values.length],
      tone: AfterglowTone.values[(id >> 4) % AfterglowTone.values.length],
    );
  }
}

class CategoryGrid extends StatelessWidget {
  const CategoryGrid({required this.groups, required this.onOpen, super.key});
  final List<LibraryGroup> groups;
  final void Function(BuildContext, LibraryGroup) onOpen;

  @override
  Widget build(BuildContext context) {
    final genres = groups.first.key.section == LibrarySection.genres;
    final scale = MediaQuery.textScalerOf(context);
    final s = AppLocalizations.of(context);
    return SliverLayoutBuilder(
      builder: (context, box) {
        final width = box.crossAxisExtent;
        final columns = (width / (genres ? 294 : 182)).round().clamp(
          1,
          genres ? 6 : 10,
        );
        final gap = genres ? 14.0 : 12.0;
        return ReflowingGrid(
          width: width,
          columns: columns,
          gap: gap,
          minimumWidth: genres ? 185 : 110,
          heightForWidth: (side) => genres
              ? math.max((side * .71).clamp(158.0, 224.0), 88 + scale.scale(48))
              : math.min(side, 162.0) + scale.scale(46) + 18,
          tiles: SliverChildBuilderDelegate((context, index) {
            final group = groups[index];
            return _CategoryTile(
              key: ValueKey(group.key),
              group: group,
              name: groupName(s, group),
              count: s.groupCount(group.count),
              onOpen: () => onOpen(context, group),
            );
          }, childCount: groups.length),
        );
      },
    );
  }
}

class _CategoryTile extends StatefulWidget {
  const _CategoryTile({
    required this.name,
    required this.group,
    required this.count,
    required this.onOpen,
    super.key,
  });
  final String name;
  final String count;
  final LibraryGroup group;
  final VoidCallback onOpen;

  @override
  State<_CategoryTile> createState() => _CategoryTileState();
}

class _CategoryTileState extends State<_CategoryTile> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final genre = widget.group.key.section == LibrarySection.genres;
    final theme = Theme.of(context);
    final poster = _Motif.forTag(widget.group.title);
    final tone = poster.tone;
    final radius = BorderRadius.circular(22);
    final lifted = _hovered || _focused;
    return Tooltip(
      message: widget.name,
      excludeFromSemantics: true,
      child: Material(
        color: genre ? tone.surface(context) : Colors.transparent,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          borderRadius: radius,
          onTap: widget.onOpen,
          onHover: (value) => setState(() => _hovered = value),
          onFocusChange: (value) => setState(() => _focused = value),
          focusColor: genre ? tone.ink.withValues(alpha: .15) : null,
          hoverColor: genre ? tone.ink.withValues(alpha: .06) : null,
          child: TweenAnimationBuilder<double>(
            duration: reduceBrowseMotion(context)
                ? Duration.zero
                : Durations.medium4,
            curve: Curves.easeOutBack,
            tween: Tween(end: lifted ? 1.0 : 0.0),
            builder: (context, t, _) => genre
                ? _poster(context, poster, t)
                : Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Column(
                      children: [
                        Expanded(
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 162),
                              child: ArtistStamp(
                                name: widget.group.title,
                                turn: t,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          widget.name,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          widget.count,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 8),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _poster(BuildContext context, _Print poster, double t) {
    final ink = poster.tone.ink;
    final paper = poster.tone.surface(context);
    return LayoutBuilder(
      builder: (context, box) {
        final side = math.min(box.maxWidth * .79, box.maxHeight * 1.04);
        final inset = box.maxWidth < 225 ? 14.0 : 18.0;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            PositionedDirectional(
              end: -side * .085,
              bottom: -side * .12,
              width: side,
              height: side * .86,
              child: Transform.rotate(
                angle: t * .105,
                child: Transform.scale(
                  scale: 1 + .08 * t,
                  child: CustomPaint(painter: _GenreArt(poster)),
                ),
              ),
            ),
            PositionedDirectional(
              start: 0,
              end: 0,
              top: 0,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      paper,
                      paper.withValues(alpha: .97),
                      paper.withValues(alpha: 0),
                    ],
                    stops: const [0, .54, 1],
                  ),
                ),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(inset, inset, inset, 26),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.name,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontSize: box.maxWidth < 240 ? 20 : 25,
                          color: ink,
                          fontWeight: FontWeight.w700,
                          height: 1.16,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        widget.count,
                        style: Theme.of(context).textTheme.bodyMedium
                            ?.copyWith(color: ink),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            PositionedDirectional(
              start: inset,
              bottom: inset,
              child: Transform.rotate(
                angle: -.64 * t,
                child: CircleAvatar(
                  radius: 18,
                  backgroundColor: ink,
                  foregroundColor: paper,
                  child: const Icon(Symbols.arrow_forward_rounded, size: 20),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class ArtistStamp extends StatelessWidget {
  const ArtistStamp({required this.name, this.turn = 0, super.key});
  final String? name;
  final double turn;

  @override
  Widget build(BuildContext context) {
    final seed = _variant(name);
    final id = (seed ^ (seed >> 7) ^ (seed >> 12)) & 0x7fffffff;
    final tone = AfterglowTone.values[id % AfterglowTone.values.length];
    final initial = name?.trim().characters.firstOrNull;
    return ExcludeSemantics(
      child: AspectRatio(
        aspectRatio: 1,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Transform.rotate(
              angle: turn * .31,
              child: CustomPaint(
                painter: _StampArt(
                  id,
                  tone.surface(context),
                  tone.ink,
                  tone.accent,
                ),
              ),
            ),
            Center(
              child: FractionallySizedBox(
                widthFactor: .47,
                heightFactor: .47,
                child: Transform.rotate(
                  angle: -.1,
                  child: FittedBox(
                    child: initial == null
                        ? Icon(Symbols.artist_rounded, color: tone.ink)
                        : Text(
                            initial,
                            style: TextStyle(
                              color: tone.ink,
                              height: 1,
                              fontFamily: 'Georgia',
                              fontFamilyFallback: const [
                                'Songti SC',
                                'SimSun',
                                'Microsoft YaHei UI',
                                'Noto Serif CJK SC',
                                'serif',
                              ],
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class GenreStamp extends StatelessWidget {
  const GenreStamp({required this.name, super.key});
  final String? name;
  @override
  Widget build(BuildContext context) {
    final poster = _Motif.forTag(name);
    return ClipRRect(
      borderRadius: BorderRadius.circular(9),
      child: ColoredBox(
        color: poster.tone.surface(context),
        child: CustomPaint(painter: _GenreArt(poster)),
      ),
    );
  }
}

class _StampArt extends CustomPainter {
  const _StampArt(this.id, this.paper, this.ink, this.accent);
  final int id;
  final Color paper, ink, accent;
  static final _shapes = [
    MaterialShapes.cookie12Sided,
    MaterialShapes.clover4Leaf,
    MaterialShapes.cookie7Sided,
    MaterialShapes.cookie4Sided,
    MaterialShapes.cookie6Sided,
    MaterialShapes.cookie9Sided,
  ];
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 200, size.height / 200);
    final brush = Paint()..color = paper;
    canvas.drawPath(
      MaterialShapeBorder(shape: _shapes[id % _shapes.length])
          .getOuterPath(const Rect.fromLTWH(12, 12, 176, 176)),
      brush,
    );
    brush
      ..color = accent.withValues(alpha: .44)
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke;
    for (var i = 0; i < 3; i++) {
      canvas.drawCircle(const Offset(105, 97), 82.0 + 5 * i, brush);
    }
    paintGlint(canvas, const Offset(149, 45), 14, ink);
    paintGlint(canvas, const Offset(45, 118), 15, accent);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_StampArt other) =>
      id != other.id ||
      paper != other.paper ||
      ink != other.ink ||
      accent != other.accent;
}

class _GenreArt extends CustomPainter {
  const _GenreArt(this.poster);
  final _Print poster;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 192, size.height / 165);
    final brush = Paint();
    final (:motif, :tone) = poster;
    final ink = tone.ink;
    final accent = tone.accent;
    final light = motif.shine;
    void tilt(double angle) {
      canvas.translate(96, 83);
      canvas.rotate(angle);
      canvas.translate(-96, -83);
    }

    switch (motif) {
      case _Motif.flower:
        for (final (radius, color) in [(80.0, accent), (50.0, light)]) {
          canvas.drawPath(
            MaterialShapeBorder(shape: MaterialShapes.flower).getOuterPath(
              Rect.fromCircle(center: const Offset(104, 85), radius: radius),
            ),
            brush..color = color,
          );
        }
        canvas.drawCircle(const Offset(104, 85), 22, brush..color = ink);
        paintGlint(canvas, const Offset(48, 51), 10, ink);
      case _Motif.bars:
        tilt(-.26);
        for (var n = 0; n < 13; n++) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(
                12 + 13.0 * n,
                74 - (n.isOdd ? 25 : 64) + math.cos(n * .9) * 13,
                10,
                n.isOdd ? 58 : 128,
              ),
              const Radius.circular(5),
            ),
            brush..color = n % 3 == 1 ? ink : accent,
          );
        }
        paintGlint(canvas, const Offset(105, 73), 32, light);
      case _Motif.hills:
        canvas.drawCircle(const Offset(104, 50), 39, brush..color = light);
        canvas.drawPath(
          Path()
            ..moveTo(0, 120)
            ..quadraticBezierTo(39, 29, 105, 79)
            ..quadraticBezierTo(171, 129, 220, 48)
            ..lineTo(220, 177)
            ..lineTo(0, 177)
            ..close(),
          brush..color = accent,
        );
        canvas.drawPath(
          Path()
            ..moveTo(5, 142)
            ..quadraticBezierTo(75, 151, 110, 111)
            ..quadraticBezierTo(145, 71, 209, 96)
            ..lineTo(209, 178)
            ..lineTo(5, 178)
            ..close(),
          brush..color = ink,
        );
        brush
          ..style = PaintingStyle.stroke
          ..strokeWidth = .95;
        for (var n = 0; n < 4; n++) {
          canvas.drawCircle(const Offset(101, 35), 53.0 + 9 * n, brush);
        }
      case _Motif.bolt:
        tilt(.40);
        canvas.drawPath(
          MaterialShapeBorder(shape: MaterialShapes.burst)
              .getOuterPath(const Rect.fromLTWH(24, 12, 150, 150)),
          brush..color = accent,
        );
        canvas.drawCircle(const Offset(99, 86), 36, brush..color = ink);
        canvas.drawPath(
          Path()
            ..moveTo(101, 31)
            ..lineTo(65, 92)
            ..lineTo(94, 92)
            ..lineTo(85, 141)
            ..lineTo(132, 73)
            ..lineTo(101, 73)
            ..close(),
          brush..color = light,
        );
      case _Motif.keys:
        tilt(.56);
        for (var n = 0; n < 6; n++) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(25.0 + n * 23, 14, 21, 128),
              const Radius.circular(7),
            ),
            brush..color = ink,
          );
        }
        for (final n in [1, 2, 4, 5]) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(16.0 + n * 23, 9, 16, 80),
              const Radius.circular(6),
            ),
            brush..color = light,
          );
        }
      case _Motif.rings:
        tilt(.44);
        brush
          ..style = PaintingStyle.stroke
          ..color = ink
          ..strokeWidth = 2.7;
        for (var n = 0; n < 13; n++) {
          canvas.save();
          canvas.translate(49.0 + 8 * n, 82);
          canvas.rotate((n * 5 - 27) * math.pi / 180);
          canvas.drawOval(const Rect.fromLTWH(-36, -68, 72, 136), brush);
          canvas.restore();
        }
        paintGlint(canvas, const Offset(98, 79), 21, accent);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GenreArt other) => poster != other.poster;
}
