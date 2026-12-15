import 'dart:math' as math;

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../playback/application/playback_controller.dart';
import '../application/library_controller.dart';
import '../domain/personal_library.dart';
import 'browse_motion.dart';
import 'song_actions.dart';

class PlayingSongFavorite extends StatelessWidget {
  const PlayingSongFavorite({
    required this.library,
    required this.playback,
    super.key,
  });

  final LibraryController library;
  final PlaybackController playback;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([playback.controls, library]),
    builder: (context, _) {
      final song = playback.snapshot.track;
      if (song == null) return const SizedBox.shrink();
      // Removing the last personal reference can retire an ID mid-playback.
      final original = song.id == null ? null : library.trackById(song.id!);
      final track = original ?? library.trackByPath(song.path);
      final replaced =
          song.identity?.replacedBy(track?.identity?.fileKey) ?? false;
      final liked =
          track != null &&
          !replaced &&
          library.snapshot.personal.liked.contains(track.id);
      return SongFavoriteButton(
        key: ObjectKey(song),
        buttonKey: const ValueKey('playback-favorite'),
        liked: liked,
        inPlayer: true,
        onPressed:
            replaced || library.blocked || library.isRetiring || library.loading
            ? null
            : () {
                if (!identical(playback.snapshot.track, song)) return;
                SongActions.applyChange(
                  context,
                  library,
                  track == null
                      ? FavoriteFile(
                          song.path,
                          expectedFileKey: song.identity?.fileKey,
                        )
                      : SetFavorites([track.id], save: !liked),
                );
              },
      );
    },
  );
}

class SongFavoriteButton extends StatelessWidget {
  const SongFavoriteButton({
    required this.buttonKey,
    required this.liked,
    required this.onPressed,
    this.inPlayer = false,
    super.key,
  });

  final Key buttonKey;
  final bool liked;
  final VoidCallback? onPressed;
  final bool inPlayer;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    return IconButton(
      key: buttonKey,
      tooltip: liked ? strings.unlikeSong : strings.likeSong,
      isSelected: liked,
      iconSize: inPlayer ? 22 : 19,
      // The rounded heart carries more visual weight above its center.
      padding: inPlayer ? const EdgeInsets.fromLTRB(8, 9, 8, 7) : null,
      color: liked ? colors.primary : colors.onSurfaceVariant,
      onPressed: onPressed,
      icon: TweenAnimationBuilder<double>(
        tween: Tween(end: liked ? 1.0 : 0.0),
        duration: reduceBrowseMotion(context)
            ? Duration.zero
            : Durations.short4,
        builder: (context, fill, _) => Transform.scale(
          scale: 1 + .14 * math.sin(math.pi * fill),
          child: Icon(Symbols.favorite_rounded, fill: fill),
        ),
      ),
    );
  }
}
