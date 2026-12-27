import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/presentation/afterglow.dart';
import '../../../../app/presentation/shape_hit_region.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/library_browse.dart';
import '../../domain/library_snapshot.dart';
import 'song_actions.dart';

/// Play and shuffle are one pair on the colored album and favorites panels.
class PrintedPlayback extends StatelessWidget {
  const PrintedPlayback({
    required this.tone,
    required this.tracks,
    required this.origin,
    this.compact = false,
    this.onPaper = true,
    super.key,
  });

  final AfterglowTone tone;
  final List<TrackSummary> tracks;
  final String origin;
  final bool compact;
  final bool onPaper;

  static double buttonSize(bool compact) => compact ? 40 : 46;

  static RoundedRectangleBorder _buttonShape({required bool leading}) {
    const outer = Radius.circular(30);
    const inner = Radius.circular(11);
    return RoundedRectangleBorder(
      borderRadius: BorderRadiusDirectional.horizontal(
        start: leading ? outer : inner,
        end: leading ? inner : outer,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context);
    final actions = SongActions.of(context);
    final play = actions.play;
    final results = LibraryResults(songs: tracks);
    final available = play != null && tracks.any((t) => t.playable);
    void start(bool shuffle) {
      final selection = results.selectAll(shuffle: shuffle, origin: origin);
      if (selection != null) play?.call(selection);
    }

    final darkSurface =
        !onPaper && Theme.of(context).brightness == Brightness.dark;
    final stock = darkSurface ? tone.ink : tone.surface(context);
    final ink = darkSurface ? tone.surface(context) : tone.ink;
    final playShape = _buttonShape(leading: true);
    final shuffleShape = _buttonShape(leading: false);
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 4.0;
        final height = buttonSize(
          compact || constraints.maxWidth < buttonSize(false) * 2 + gap,
        );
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
                child: Tooltip(
                  message: label ? '' : s.playAll,
                  child: FilledButton(
                    key: const ValueKey('collection-play'),
                    onPressed: available ? () => start(false) : null,
                    style: FilledButton.styleFrom(
                      minimumSize: Size(height, height),
                      visualDensity: VisualDensity.standard,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      backgroundColor: ink,
                      foregroundColor: stock,
                      disabledBackgroundColor: ink.withValues(alpha: .12),
                      disabledForegroundColor: ink.withValues(alpha: .58),
                      padding: EdgeInsets.symmetric(horizontal: label ? 16 : 6),
                      shape: playShape,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Symbols.play_arrow_rounded,
                          fill: 1,
                          size: 22,
                        ),
                        if (label) ...[
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              s.playAll,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: gap),
            ShapeHitRegion(
              shape: shuffleShape,
              child: IconButton(
                key: const ValueKey('collection-shuffle'),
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
          ],
        );
      },
    );
  }
}
