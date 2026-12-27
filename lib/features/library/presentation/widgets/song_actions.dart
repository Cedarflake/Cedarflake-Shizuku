import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../../../app/presentation/app_notifications.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../playback/application/playback_controller.dart';
import '../../../playback/application/playback_session.dart';
import '../../application/library_controller.dart';
import '../../application/library_failure.dart';
import '../../domain/library_browse.dart';
import '../../domain/library_snapshot.dart';

typedef EnqueueSongs = void Function(
  List<TrackSummary> tracks, {
  required bool next,
});
typedef SongAction = Future<void> Function(
  BuildContext context,
  List<TrackSummary> tracks,
);

typedef EditSongs = Future<void> Function(
  BuildContext context,
  List<TrackSummary> tracks, {
  required bool playlistOrder,
});

class AddToQueueButton extends StatelessWidget {
  const AddToQueueButton({required this.tracks, super.key});

  final List<TrackSummary> tracks;

  @override
  Widget build(BuildContext context) {
    final enqueue = SongActions.of(context).enqueue;
    return IconButton(
      tooltip: AppLocalizations.of(context).addToQueue,
      onPressed: enqueue != null && tracks.any((track) => track.playable)
          ? () => enqueue(tracks, next: false)
          : null,
      icon: const Icon(Symbols.queue_music_rounded),
    );
  }
}

class SongActions extends InheritedWidget {
  SongActions({
    required this.library,
    required this.session,
    required this.current,
    this.enqueue,
    this.play,
    this.addToPlaylist,
    this.edit,
    required super.child,
    super.key,
  }) : _revision = (library.snapshot, library.canMutate);
  final (LibrarySnapshot, bool) _revision;

  final LibraryController library;
  final PlaybackSession? session;
  PlaybackController? get playback => session?.playback;
  final LibraryTrackReference? current;
  final EnqueueSongs? enqueue;
  final ValueChanged<LibrarySelection>? play;
  final SongAction? addToPlaylist;
  final EditSongs? edit;

  // Drag proxies live in the root overlay, outside the browsing subtree.
  SongActions wrap(Widget child) => SongActions(
    library: library,
    session: session,
    current: current,
    enqueue: enqueue,
    play: play,
    addToPlaylist: addToPlaylist,
    edit: edit,
    child: child,
  );

  static SongActions of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SongActions>()!;

  bool isCurrent(TrackSummary track) =>
      current?.id == track.id ||
      current != null &&
          current!.id == null &&
          p.equals(current!.path, track.path);

  Future<int?> change(BuildContext context, Future<int> Function() change) =>
      applyChange(context, library, change);

  static Future<int?> applyChange(
    BuildContext context,
    LibraryController library,
    Future<int> Function() change, {
    bool favorite = false,
  }) async {
    final notices = AppNotifications.of(context);
    final strings = AppLocalizations.of(context);
    try {
      return await change();
    } catch (error) {
      if (notices.mounted && !library.isRetiring) {
        final message = error == LibraryFailure.changed
            ? strings.listChanged
            : error == LibraryFailure.busy
            ? strings.libraryBusy
            : favorite
            ? strings.collectionError
            : strings.playlistError;
        notices.show(SnackBar(content: Text(message)));
      }
      return null;
    }
  }

  void favorite(
    BuildContext context,
    List<TrackSummary> tracks, {
    bool album = false,
  }) {
    applyChange(
      context,
      library,
      () => library.collections.toggleFavorites(tracks, album: album),
      favorite: true,
    );
  }

  List<Widget> menu(
    BuildContext context,
    List<TrackSummary> tracks, {
    required VoidCallback onReturn,
    ValueChanged<List<TrackSummary>>? remove,
  }) {
    final s = AppLocalizations.of(context);
    final canPlay = enqueue != null && tracks.any((track) => track.playable);
    final liked = library.collections.saved(tracks);
    return [
      if (canPlay) ...[
        MenuItemButton(
          onPressed: () => enqueue!(tracks, next: true),
          leadingIcon: const Icon(Symbols.playlist_play_rounded),
          child: Text(s.playNext),
        ),
        MenuItemButton(
          onPressed: () => enqueue!(tracks, next: false),
          leadingIcon: const Icon(Symbols.queue_music_rounded),
          child: Text(s.addToQueue),
        ),
      ],
      MenuItemButton(
        onPressed: () => favorite(context, tracks),
        leadingIcon: Icon(Symbols.favorite_rounded, fill: liked ? 1 : 0),
        child: Text(liked ? s.unlikeSong : s.likeSong),
      ),
      if (addToPlaylist != null)
        MenuItemButton(
          onPressed: () =>
              addToPlaylist!(context, tracks).whenComplete(onReturn),
          leadingIcon: const Icon(Symbols.playlist_add_rounded),
          child: Text(s.addToPlaylist),
        ),
      if (edit != null && tracks.length > 1)
        MenuItemButton(
          key: const ValueKey('edit-selected-tags'),
          onPressed: () => edit!(
            context,
            tracks,
            playlistOrder: remove != null,
          ).whenComplete(onReturn),
          leadingIcon: const Icon(Symbols.edit_rounded),
          child: Text(s.editTags),
        ),
      if (remove != null)
        MenuItemButton(
          onPressed: () => remove(tracks),
          leadingIcon: const Icon(Symbols.playlist_remove_rounded),
          child: Text(s.removeFromPlaylist),
        ),
    ];
  }

  @override
  bool updateShouldNotify(SongActions oldWidget) =>
      session != oldWidget.session ||
      _revision != oldWidget._revision ||
      current != oldWidget.current ||
      library != oldWidget.library ||
      play != oldWidget.play ||
      enqueue != oldWidget.enqueue ||
      addToPlaylist != oldWidget.addToPlaylist ||
      edit != oldWidget.edit;
}
