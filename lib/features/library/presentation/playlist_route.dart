import 'package:material_ui/material_ui.dart';

import '../../../app/presentation/container_transform.dart';
import '../domain/personal_library.dart';
import 'playlist_detail.dart';
import 'song_actions.dart';

const playlistTileRadius = 20.0;

bool _instant(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context) ||
    MediaQuery.reduceMotionOf(context);

void openPlaylist(BuildContext tile, Playlist playlist) {
  if (ModalRoute.isCurrentOf(tile) != true) return;
  final navigator = Navigator.of(tile);
  final instant = _instant(tile);
  final storage = PageStorage.of(tile);
  final bounds = _tileBounds(tile, navigator);
  if (bounds == null) return;
  var source = bounds;
  late final PageRoute<void> route;
  void back() {
    if (!route.isCurrent || !navigator.mounted) return;
    if (_instant(navigator.context) || !tile.mounted) {
      navigator.removeRoute(route);
      return;
    }
    source = _tileBounds(tile, navigator) ?? source;
    navigator.pop();
  }

  route = PageRouteBuilder<void>(
    transitionDuration: instant ? Duration.zero : Durations.long2,
    reverseTransitionDuration: instant ? Duration.zero : Durations.medium2,
    pageBuilder: (context, _, _) {
      final library = SongActions.of(context).library;
      final current = library.snapshot.personal.playlist(playlist.id);
      return Material(
        color: Theme.of(context).colorScheme.surfaceBright,
        child: PageStorage(
          bucket: storage,
          child: PlaylistDetail(playlist: current ?? playlist, onBack: back),
        ),
      );
    },
    transitionsBuilder: (context, animation, _, child) {
      final surface = Theme.of(context).colorScheme.surfaceBright;
      return ContainerTransform(
        animation: animation,
        curve: Curves.easeInOutCubicEmphasized,
        reverseCurve: Curves.easeInOutCubicEmphasized.flipped,
        // Fade the list by visible area, not time. On return the emphasized
        // motion moves the clipping edge past the title early in the flight.
        contentInterval: const Interval(.82, 1),
        sourceBounds: () => source,
        closedRadius: playlistTileRadius,
        closedColor: Theme.of(context).colorScheme.surfaceContainerHighest,
        openColor: surface,
        child: child,
      );
    },
  );
  navigator.push(route);
}

Rect? _tileBounds(BuildContext tile, NavigatorState navigator) {
  final item = tile.findRenderObject();
  final viewport = navigator.context.findRenderObject();
  if (item is! RenderBox ||
      viewport is! RenderBox ||
      !item.attached ||
      !item.hasSize ||
      !viewport.hasSize) {
    return null;
  }
  return MatrixUtils.transformRect(
    item.getTransformTo(viewport),
    Offset.zero & item.size,
  );
}
