import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/presentation/afterglow.dart';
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

    final height = compact ? 40.0 : 46.0;
    final darkSurface =
        !onPaper && Theme.of(context).brightness == Brightness.dark;
    final stock = darkSurface ? tone.ink : tone.surface(context);
    final ink = darkSurface ? tone.surface(context) : tone.ink;
    return LayoutBuilder(
      builder: (context, constraints) {
        final label =
            !compact &&
            constraints.maxWidth >=
                48 + MediaQuery.textScalerOf(context).scale(124);
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Tooltip(
                message: label ? '' : s.playAll,
                child: FilledButton(
                  key: const ValueKey('collection-play'),
                  onPressed: available ? () => start(false) : null,
                  style: FilledButton.styleFrom(
                    minimumSize: Size(height, height),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    backgroundColor: ink,
                    foregroundColor: stock,
                    disabledBackgroundColor: ink.withValues(alpha: .12),
                    disabledForegroundColor: ink.withValues(alpha: .58),
                    padding: EdgeInsets.symmetric(horizontal: label ? 16 : 6),
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadiusDirectional.horizontal(
                        start: Radius.circular(30),
                        end: Radius.circular(11),
                      ),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Symbols.play_arrow_rounded, fill: 1, size: 22),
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
            const SizedBox(width: 4),
            IconButton(
              key: const ValueKey('collection-shuffle'),
              tooltip: s.shufflePlayback,
              onPressed: available ? () => start(true) : null,
              style: IconButton.styleFrom(
                fixedSize: Size.square(height),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadiusDirectional.horizontal(
                    start: Radius.circular(11),
                    end: Radius.circular(30),
                  ),
                ),
                foregroundColor: ink,
                backgroundColor: ink.withValues(alpha: .12),
                disabledForegroundColor: ink.withValues(alpha: .52),
              ),
              icon: const Icon(Symbols.shuffle_rounded, size: 21),
            ),
          ],
        );
      },
    );
  }
}
