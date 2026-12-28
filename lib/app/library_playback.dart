import 'dart:async';

import '../features/library/application/library_controller.dart';
import '../features/library/application/library_read_model.dart';
import '../features/library/domain/library_browse.dart';
import '../features/library/domain/library_snapshot.dart';
import '../features/library/domain/personal_library.dart';
import '../features/playback/application/listening/listening_controller.dart';
import '../features/playback/application/playback_controller.dart';
import '../features/playback/application/playback_session.dart';
import '../features/playback/domain/playback_queue.dart';
import '../features/playback/domain/playback_state.dart';
import '../features/tags/domain/tag_update.dart';

PlaybackTrack libraryPlaybackTrack(TrackSummary track) => PlaybackTrack(
  id: track.id,
  identity: track.identity,
  unavailable: !track.playable,
  path: track.path,
  title: track.title,
  artist: track.artist,
  album: track.album,
  trackNumber: track.trackNumber,
  discNumber: track.discNumber,
  artworkPath: track.artworkPath,
  measuredDuration: track.durationMeasured && track.durationMs != null
      ? Duration(milliseconds: track.durationMs!)
      : null,
);

final class LibraryQueueCommands {
  const LibraryQueueCommands(this._library, this._session);

  final LibraryReadModel _library;
  final PlaybackSession _session;

  Future<void> play(LibrarySelection selection) => _session.playCollection(
    () async {
      if (_library.isRetiring || _library.blocked) throw QueueFailure.load;
      return _resolve(selection.tracks);
    },
    selected: libraryPlaybackTrack(selection.selected),
    shuffle: selection.shuffle,
    origin: selection.origin,
    source: selection.source,
  );

  void enqueue(List<TrackSummary> songs, {required bool next}) {
    if (_session.isRetiring || _library.isRetiring || _library.blocked) return;
    final tracks = _resolve(songs, existing: _session.snapshot.entries.length);
    _session.enqueue(tracks, next: next);
  }

  // Preserve order and duplicates from the view. Resolve paths and availability
  // from the current catalog, including on a retry after a refresh.
  List<PlaybackTrack> _resolve(List<TrackSummary> songs, {int existing = 0}) {
    final tracks = <PlaybackTrack>[];
    for (final selected in songs) {
      final track = _library.trackById(selected.id);
      if (track == null || !track.playable) continue;
      tracks.add(libraryPlaybackTrack(track));
      // One extra entry lets the session reject the entire oversized request.
      if (existing + tracks.length > QueueSnapshot.maxEntries) break;
    }
    return tracks;
  }
}

List<PlaylistSong> playlistSongsFromQueue(Iterable<PlaybackTrack> tracks) => [
  for (final track in tracks)
    (id: track.id, path: track.path, expectedFileKey: track.identity?.fileKey),
];

PlaybackTrack resolveLibraryTrack(
  LibraryController library,
  PlaybackTrack track,
) {
  final id = track.id;
  if (id == null) return track;
  final current = library.trackById(id);
  if (current == null ||
      (current.path == track.path &&
          current.identity?.fileKey == track.identity?.fileKey &&
          current.playable == !track.unavailable)) {
    return track;
  }
  return libraryPlaybackTrack(current);
}

Future<void> refreshEditedTracks(
  LibraryController library,
  PlaybackSession? session,
  Map<int, EditedFile> edited,
) async {
  if (edited.isEmpty || library.isRetiring) return;
  await library.refresh();
  if (session == null || session.isRetiring) return;
  final changes = <String, ({String previousKey, PlaybackTrack track})>{};
  for (final entry in edited.entries) {
    final track = library.trackById(entry.key);
    final file = entry.value;
    if (track == null ||
        track.identity?.key != file.token ||
        track.identity?.fileKey != file.after) {
      continue;
    }
    changes[file.token] = (
      previousKey: file.before,
      track: libraryPlaybackTrack(track),
    );
  }
  session.refreshMetadata(changes);
}

/// Connects the active song to the catalog without blocking an Explorer open
/// on startup scans or changing a queue in response to synchronization.
class LibraryPlaybackBinding {
  LibraryPlaybackBinding(this._library, this._playback, this._listening) {
    _playback.controls.addListener(_onPlayback);
    _library.addListener(_onCatalog);
    _onPlayback();
  }

  final LibraryController _library;
  final PlaybackController _playback;
  final ListeningController _listening;
  PlaybackTrack? _selected;
  PlaybackTrack? _lastFailure;
  bool _awaitingIdentity = false;

  void _onPlayback() {
    final track = _playback.snapshot.track;
    if (!identical(track, _selected)) {
      _selected = track;
      _awaitingIdentity =
          track != null && track.id == null && track.identity == null;
      _onCatalog();
    } else {
      _checkFailedTrack();
    }
  }

  void _onCatalog() {
    if (_library.isRetiring || _playback.isRetiring) return;
    final track = _selected;
    if (_awaitingIdentity && track != null) {
      final identity = _library.trackByPath(track.path)?.identity;
      if (identity != null) {
        _awaitingIdentity = false;
        _listening.bindIdentity(track, identity);
      }
    }
    _checkFailedTrack();
  }

  void _checkFailedTrack() {
    final track = _selected;
    if (_playback.snapshot.failure != PlaybackFailure.invalidMedia) {
      _lastFailure = null;
      return;
    }
    if (track == null ||
        track.id == null ||
        identical(track, _lastFailure) ||
        !_library.canMutate ||
        _playback.isRetiring) {
      return;
    }
    _lastFailure = track;
    final current = _library.trackById(track.id!);
    if (current != null && current.path == track.path && current.playable) {
      unawaited(_library.retryTrack(track.id!));
    }
  }

  void dispose() {
    _library.removeListener(_onCatalog);
    _playback.controls.removeListener(_onPlayback);
  }
}
