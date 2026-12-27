import 'dart:math' as math;

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/presentation/afterglow.dart';
import '../../../../app/presentation/shape_hit_region.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../playback/domain/playback_queue.dart';
import '../../domain/library_browse.dart';
import '../../domain/library_snapshot.dart';
import '../motion/browse_motion.dart';
import 'collection_play_control.dart';
import 'song_actions.dart';

/// Play and shuffle are one pair on the colored album and favorites panels.
class PrintedPlayback extends StatelessWidget {
  const PrintedPlayback({
    required this.tone,
    required this.tracks,
    required this.origin,
    required this.source,
    this.disclosure,
    this.compact = false,
    this.onPaper = true,
    super.key,
  });

  final AfterglowTone tone;
  final List<TrackSummary> tracks;
  final String origin;
  final QueueSource source;
  final ({double progress, double hover, bool active})? disclosure;
  final bool compact;
  final bool onPaper;

  static double buttonSize(bool compact) => compact ? 40 : 46;

  static RoundedRectangleBorder _buttonShape({
    required bool leading,
    double expansion = 1,
  }) {
    const outer = Radius.circular(30);
    final inner = Radius.circular(30 - 19 * expansion);
    return RoundedRectangleBorder(
      borderRadius: BorderRadiusDirectional.horizontal(
        start: leading ? outer : inner,
        end: leading ? inner : outer,
      ),
    );
  }

  Widget _contents(
    CollectionCommand command,
    Widget arrow,
    double swap,
    double extend,
    bool label,
  ) {
    final icon = BrowseSwap(
      identity: command.icon,
      alignment: Alignment.center,
      child: Icon(command.icon, fill: 1, size: 22),
    );
    final text = BrowseSwap(
      identity: command.label,
      resize: true,
      alignment: AlignmentDirectional.centerStart,
      child: Text(command.label, maxLines: 1, overflow: TextOverflow.ellipsis),
    );
    // Move the leading edge and reveal the whole word together. Clipping a
    // label at its natural size leaves half a character at the moving edge.
    final title = Padding(
      padding: const EdgeInsetsDirectional.only(start: 6),
      child: text,
    );
    return Semantics(
      label: command.label,
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox.square(
            dimension: 22,
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (swap < .55)
                  Transform.scale(
                    scale: 1 - swap,
                    child: Opacity(opacity: 1 - swap / .55, child: arrow),
                  ),
                Transform.scale(
                  scale: .4 + .6 * swap,
                  child: Opacity(
                    opacity: const Interval(.24, 1).transform(swap),
                    child: icon,
                  ),
                ),
              ],
            ),
          ),
          if (label)
            Flexible(
              child: Align(
                widthFactor: extend,
                heightFactor: 1,
                alignment: AlignmentDirectional.centerStart,
                child: Transform.scale(
                  scale: extend,
                  alignment: AlignmentDirectional.centerStart,
                  child: Opacity(
                    opacity: const Interval(.55, .96).transform(extend),
                    child: title,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context);
    final actions = SongActions.of(context);
    final play = actions.play;
    final results = LibraryResults(songs: tracks);
    void start(bool shuffle) {
      final selection = results.selectAll(
        shuffle: shuffle,
        origin: origin,
        source: source,
      );
      if (selection != null) play?.call(selection);
    }

    final darkSurface =
        !onPaper && Theme.of(context).brightness == Brightness.dark;
    final stock = darkSurface ? tone.ink : tone.surface(context);
    final ink = darkSurface ? tone.surface(context) : tone.ink;
    final progress = disclosure?.progress ?? 1.0;
    final active = disclosure?.active ?? true;
    final hover = disclosure?.hover ?? 0.0;
    final swap = const Interval(0, .42).transform(progress);
    final extend = const Interval(.14, 1).transform(progress);
    final reveal = const Interval(.36, .96).transform(progress);
    final mainFill = ink.withValues(alpha: 1 - .89 * (1 - hover) * (1 - swap));
    final arrow = Transform.rotate(
      angle: hover * math.pi / 4,
      child: Icon(
        Symbols.north_east_rounded,
        size: 20,
        color: contrastingInk(ink, stock)(Color.alphaBlend(mainFill, stock)),
      ),
    );
    if (progress == 0 && !active) {
      return Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(shape: BoxShape.circle, color: mainFill),
        child: arrow,
      );
    }
    final available = play != null && tracks.any((t) => t.playable);
    final playShape = _buttonShape(leading: true, expansion: extend);
    final shuffleShape = _buttonShape(leading: false);
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 4.0;
        final expandedHeight = buttonSize(
          compact || constraints.maxWidth < buttonSize(false) * 2 + gap,
        );
        final height = 38 + (expandedHeight - 38) * progress;
        final label =
            !compact &&
            constraints.maxWidth >=
                48 + MediaQuery.textScalerOf(context).scale(124);
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: ShapeHitRegion(
                shape: playShape,
                child: CollectionPlayControl(
                  source: source,
                  start: available ? () => start(false) : null,
                  builder: (context, command) => Tooltip(
                    message: label ? '' : command.label,
                    excludeFromSemantics: true,
                    child: FilledButton(
                      key: active ? const ValueKey('collection-play') : null,
                      onPressed: command.onPressed,
                      style: FilledButton.styleFrom(
                        minimumSize: Size(height, height),
                        fixedSize: Size.fromHeight(height),
                        visualDensity: VisualDensity.standard,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        animationDuration: disclosure == null
                            ? null
                            : Duration.zero,
                        backgroundColor: mainFill,
                        foregroundColor: stock,
                        disabledBackgroundColor: command.opening
                            ? ink
                            : ink.withValues(alpha: .12),
                        disabledForegroundColor: command.opening
                            ? stock
                            : ink.withValues(alpha: .58),
                        padding: EdgeInsets.symmetric(
                          horizontal: label ? 6 + 10 * extend : 6,
                        ),
                        shape: playShape,
                      ),
                      child: _contents(command, arrow, swap, extend, label),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: gap),
            Visibility(
              visible: reveal > 0,
              maintainState: true,
              maintainAnimation: true,
              maintainSize: true,
              child: Transform.scale(
                scale: reveal,
                child: ShapeHitRegion(
                  shape: shuffleShape,
                  child: IconButton(
                    key: active ? const ValueKey('collection-shuffle') : null,
                    tooltip: s.shufflePlayback,
                    onPressed: available ? () => start(true) : null,
                    style: IconButton.styleFrom(
                      fixedSize: Size.square(height),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: shuffleShape,
                      foregroundColor: ink,
                      backgroundColor: ink.withValues(alpha: .12),
                      disabledForegroundColor: ink.withValues(alpha: .52),
                    ),
                    icon: const Icon(Symbols.shuffle_rounded, size: 21),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
