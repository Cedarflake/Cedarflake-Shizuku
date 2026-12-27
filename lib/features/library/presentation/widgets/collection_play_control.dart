import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../playback/domain/playback_queue.dart';
import 'song_actions.dart';

typedef CollectionCommand = ({
  IconData icon,
  String label,
  bool opening,
  VoidCallback? onPressed,
});

/// Both header layouts use the same transport. Clock updates stay in the bar.
class CollectionPlayControl extends StatelessWidget {
  const CollectionPlayControl({
    required this.source,
    required this.start,
    required this.builder,
    super.key,
  });

  final QueueSource? source;
  final VoidCallback? start;
  final Widget Function(BuildContext, CollectionCommand) builder;

  @override
  Widget build(BuildContext context) {
    final session = SongActions.of(context).session;
    final key = source;
    final s = AppLocalizations.of(context);
    if (session == null || key == null) {
      return builder(context, (
        icon: Symbols.play_arrow_rounded,
        label: s.playAll,
        opening: false,
        onPressed: start,
      ));
    }

    CollectionAction resolve() =>
        session.collectionAction(key, available: start != null);
    return ListenableBuilder(
      listenable: Listenable.merge([session, session.playback.controls]),
      builder: (context, _) {
        final action = resolve();
        final opening = action == CollectionAction.opening;
        final (icon, label) = switch (action) {
          CollectionAction.opening when !session.changingTrack => (
            Symbols.hourglass_top_rounded,
            s.contentLoading,
          ),
          CollectionAction.opening ||
          CollectionAction.pause => (Symbols.pause_rounded, s.pause),
          CollectionAction.resume => (
            Symbols.play_arrow_rounded,
            s.continueListening,
          ),
          CollectionAction.replay => (Symbols.replay_rounded, s.replay),
          _ => (Symbols.play_arrow_rounded, s.playAll),
        };
        void invoke() {
          // Two clicks may arrive before a frame can refresh the command.
          if (resolve() != action) return;
          switch (action) {
            case CollectionAction.start:
              start!();
            case CollectionAction.pause:
            case CollectionAction.resume:
              session.toggleOrRetry();
            case CollectionAction.replay:
              session.replayQueue();
            case CollectionAction.opening:
            case CollectionAction.unavailable:
              return;
          }
        }

        return builder(context, (
          icon: icon,
          label: label,
          opening: opening,
          onPressed: opening || action == CollectionAction.unavailable
              ? null
              : invoke,
        ));
      },
    );
  }
}
