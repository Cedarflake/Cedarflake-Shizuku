import 'dart:convert';

import 'package:path/path.dart' as p;

import '../../../audio/song_identity.dart';
import '../../playback/domain/playback_queue.dart';
import 'library_snapshot.dart';

typedef LibraryTrackReference = ({int? id, String path});

typedef LibrarySelection = ({
  List<TrackSummary> tracks,
  TrackSummary selected,
  bool? shuffle,
  String? origin,
  QueueSource? source,
});

enum LibrarySection { songs, albums, artists, genres, folders }

enum TrackOrder { title, artist, album, duration, sequence }

typedef LibrarySort = ({TrackOrder order, bool descending});

typedef CollectionKey = ({
  LibrarySection section,
  String? name,
  String? directory,
  int? sourceId,
});

CollectionKey albumKey(String? album, String trackPath) => (
  section: LibrarySection.albums,
  name: album?.toLowerCase(),
  directory: SongIdentity.pathKey(p.dirname(trackPath)),
  sourceId: null,
);

CollectionKey _tagKey(LibrarySection kind, String? name) =>
    (section: kind, name: name?.toLowerCase(), directory: null, sourceId: null);

abstract final class LibrarySources {
  static const liked = QueueSource('liked');
  static const savedAlbums = QueueSource('savedAlbums');
  static const recent = QueueSource('recent');
  static const added = QueueSource('added');

  static QueueSource playlist(int id) => QueueSource('playlist/$id');

  static QueueSource group(CollectionKey key, {CollectionKey? scope}) {
    List<Object?> parts(CollectionKey group) => [
      group.section.name,
      group.name,
      group.sourceId,
      group.directory,
    ];
    return QueueSource(
      jsonEncode([parts(key), if (scope != null) parts(scope)]),
    );
  }
}

class LibraryGroup {
  LibraryGroup(this.key, this.title);
  LibraryGroup.genre(String? name)
    : this(_tagKey(LibrarySection.genres, name), name);

  final CollectionKey key;
  final String? title;
  String? artwork;
  String? artist;
  int count = 0;
  bool unavailable = true;
  bool hasDirectSongs = false;
  bool hasSubfolders = false;
  late final List<String> folderCovers = [];

  void add(TrackSummary track) {
    count++;
    unavailable &= track.missing;
    artwork ??= track.artworkPath;
    final credit = track.albumArtist ?? track.artist;
    if (count == 1) {
      artist = credit;
    } else if (credit != null && artist != credit) {
      artist = null;
    }
  }
}

// Keep deduplication keys in the query worker, out of the published groups.
class _Folder {
  _Folder(CollectionKey key, String title) : group = LibraryGroup(key, title);

  final LibraryGroup group;
  final _keys = <String>{};

  void add(TrackSummary track, {required bool direct}) {
    group.add(track);
    group.hasDirectSongs |= direct;
    group.hasSubfolders |= !direct;
    final path = track.artworkPath;
    final covers = group.folderCovers;
    if (covers.length == 4 || path == null || path.isEmpty) return;
    if (covers.contains(path) || !_keys.add(track.artworkKey ?? path)) return;
    covers.add(path);
  }
}

class LibraryResults {
  const LibraryResults({
    this.songs = const [],
    this.descendants = const [],
    this.groups = const [],
    this.albumTrackIds = const {},
  });
  final List<TrackSummary> songs;
  final List<TrackSummary> descendants;
  final List<LibraryGroup> groups;
  // Only the album tab builds this index. Keep IDs instead of copying the
  // whole catalog back from the query isolate.
  final Map<CollectionKey, List<int>> albumTrackIds;
  bool get empty => songs.isEmpty && groups.isEmpty;

  LibrarySelection select(
    TrackSummary song, {
    String? origin,
    QueueSource? source,
  }) => (
    tracks: songs,
    selected: song,
    shuffle: null,
    origin: origin,
    source: source,
  );

  // A row starts its visible list. Only the collection actions recurse.
  LibrarySelection? selectAll({
    required bool shuffle,
    String? origin,
    QueueSource? source,
  }) {
    final tracks = descendants.isEmpty ? songs : descendants;
    final first = tracks.where((track) => track.playable).firstOrNull;
    return first == null
        ? null
        : (
            tracks: tracks,
            selected: first,
            shuffle: shuffle,
            origin: origin,
            source: source,
          );
  }
}

class LibraryQuery {
  const LibraryQuery(
    this.section,
    this.sort, {
    this.group,
    this.search = '',
    this.scope,
  });
  final LibrarySection section;
  final LibrarySort sort;
  final CollectionKey? group;
  final String search;
  final CollectionKey? scope;

  bool get isSearch => search.isNotEmpty && group == null;
  bool get isRoot => group == null && !isSearch;
  bool get isFolder => group?.section == LibrarySection.folders;

  LibraryResults evaluate(LibrarySnapshot catalog) {
    if (isRoot &&
        section == LibrarySection.songs &&
        sort.order == TrackOrder.title &&
        !sort.descending) {
      // The worker already published this ordering.
      return LibraryResults(songs: catalog.tracks);
    }
    final terms = search.toLowerCase().split(RegExp(r'\s+'));
    bool matches(String? value) {
      if (value == null) return false;
      final normalized = value.toLowerCase();
      return terms.every(normalized.contains);
    }

    final songs = <TrackSummary>[];
    final descendants = <TrackSummary>[];
    final groups = <CollectionKey, LibraryGroup>{};
    final folders = <CollectionKey, _Folder>{};
    final albumTracks = <CollectionKey, List<TrackSummary>>{};
    final folder = isFolder ? group!.directory : null;
    final folderPrefix = folder == null
        ? null
        : folder.endsWith(p.separator)
        ? folder
        : folder + p.separator;
    String foldPath(String path) =>
        p.style == p.Style.windows ? path.toLowerCase() : path;
    final foldedPrefix = folderPrefix == null ? null : foldPath(folderPrefix);
    final kind = group?.section ?? section;
    final tracks = _withinScope(catalog.tracks);
    if (group == null && kind == LibrarySection.folders) {
      _folders(catalog, tracks, matches, folders);
    } else {
      for (final track in tracks) {
        if (folderPrefix != null && foldedPrefix != null) {
          if (track.sourceId != group!.sourceId ||
              !foldPath(track.path).startsWith(foldedPrefix)) {
            continue;
          }
          descendants.add(track);
          final separator = track.path.indexOf(
            p.separator,
            folderPrefix.length,
          );
          if (separator == -1) {
            songs.add(track);
          } else {
            final path = track.path.substring(0, separator);
            final key = folderKey(group!.sourceId!, path);
            final child = folders[key] ??= _Folder(key, p.basename(path));
            child.add(
              track,
              direct: track.path.indexOf(p.separator, separator + 1) < 0,
            );
          }
          continue;
        }
        if (kind == LibrarySection.songs) {
          if (!isSearch || matches(track.title)) {
            songs.add(track);
          }
          continue;
        }

        for (final name in _labels(track, kind)) {
          if (isSearch && !matches(name)) continue;
          final key = kind == LibrarySection.albums
              ? albumKey(name, track.path)
              : _tagKey(kind, name);
          if (group != null) {
            if (key == group) songs.add(track);
          } else {
            (groups[key] ??= LibraryGroup(key, name)).add(track);
            if (isRoot && kind == LibrarySection.albums) {
              (albumTracks[key] ??= []).add(track);
            }
          }
        }
      }
    }
    final listing = [
      ...groups.values,
      for (final folder in folders.values) folder.group,
    ];
    listing.sort((a, b) {
      if ((a.title == null) != (b.title == null)) {
        return a.title == null ? 1 : -1;
      }
      final name = _text(a.title, b.title);
      final result = name != 0 ? name : _text(a.key.directory, b.key.directory);
      return sort.descending ? -result : result;
    });
    songs.sort(sort.compareTracks);
    descendants.sort(sort.compareTracks);
    return LibraryResults(
      songs: songs,
      groups: listing,
      // Both the displayed record and its detail rows use the same order.
      // Large groups are sorted once in the query worker, never on hover.
      albumTrackIds: {
        for (final entry in albumTracks.entries)
          entry.key: [
            for (final track in (entry.value..sort(sort.compareTracks)))
              track.id,
          ],
      },
      descendants: descendants,
    );
  }

  void _folders(
    LibrarySnapshot catalog,
    Iterable<TrackSummary> tracks,
    bool Function(String?) matches,
    Map<CollectionKey, _Folder> folders,
  ) {
    final roots = {for (final source in catalog.sources) source.id: source};
    final inDirectory = scope?.section == LibrarySection.folders;
    _Folder? consider(int id, String path) {
      final key = folderKey(id, path);
      if (folders[key] case final existing?) return existing;
      final title = p.basename(path);
      if (isSearch && !matches(title)) return null;
      return folders[key] = _Folder(key, title);
    }

    if (scope == null) {
      for (final source in catalog.sources) {
        consider(source.id, source.path);
      }
    }
    // Resolve matching ancestors once per directory, then feed songs to
    // those matches in catalog order, including later songs from the same path.
    final known = <(int, String), List<(_Folder, bool)>>{};
    for (final track in tracks) {
      final id = track.sourceId;
      if (id == null) continue;
      final root = inDirectory ? scope!.directory : roots[id]?.path;
      if (root == null) continue;
      final directory = p.dirname(track.path);
      final parents = known.putIfAbsent((id, directory), () {
        if (!p.isWithin(root, track.path)) return const [];
        final found = <(_Folder, bool)>[];
        if (!inDirectory) {
          if (consider(id, root) case final source?) {
            found.add((source, p.equals(directory, root)));
          }
        }
        var path = directory;
        while (isSearch && p.isWithin(root, path)) {
          if (consider(id, path) case final match?) {
            found.add((match, path == directory));
          }
          path = p.dirname(path);
        }
        return found;
      });
      for (final (folder, direct) in parents) {
        folder.add(track, direct: direct);
      }
    }
    for (final folder in folders.values) {
      folder.group.unavailable =
          roots[folder.group.key.sourceId]?.state ==
          SourceScanState.unavailable;
    }
  }

  Iterable<TrackSummary> _withinScope(List<TrackSummary> tracks) {
    final key = scope;
    if (key == null) return tracks;
    if (key.section == LibrarySection.folders) {
      return tracks.where(
        (track) =>
            track.sourceId == key.sourceId &&
            p.isWithin(key.directory!, track.path),
      );
    }
    return tracks.where((track) {
      if (key.section == LibrarySection.albums) {
        return albumKey(track.album, track.path) == key;
      }
      return _labels(
        track,
        key.section,
      ).any((name) => name?.toLowerCase() == key.name);
    });
  }

  Iterable<String?> _labels(TrackSummary track, LibrarySection kind) =>
      switch (kind) {
        LibrarySection.albums => [track.album],
        LibrarySection.artists => tagNames(track.artist),
        LibrarySection.genres => tagNames(track.genre),
        LibrarySection.songs || LibrarySection.folders => const [],
      };
}

int compareTrackTitles(TrackSummary a, TrackSummary b) {
  final name = _text(a.title, b.title);
  return name != 0 ? name : a.id.compareTo(b.id);
}

extension LibraryOrdering on LibrarySort {
  int compareTracks(TrackSummary a, TrackSummary b) {
    final value = switch (order) {
      TrackOrder.title => 0,
      TrackOrder.artist => _text(a.artist, b.artist),
      TrackOrder.album => _text(a.album, b.album),
      TrackOrder.duration => (a.durationMs ?? 0).compareTo(b.durationMs ?? 0),
      TrackOrder.sequence => _sequence(a, b),
    };
    final stable = value != 0 ? value : compareTrackTitles(a, b);
    return descending ? -stable : stable;
  }
}

CollectionKey folderKey(int sourceId, String path) => (
  section: LibrarySection.folders,
  name: null,
  directory: path,
  sourceId: sourceId,
);

int _sequence(TrackSummary a, TrackSummary b) {
  final disc = (a.discNumber ?? 1).compareTo(b.discNumber ?? 1);
  return disc != 0
      ? disc
      : (a.trackNumber ?? 0x7fffffff).compareTo(b.trackNumber ?? 0x7fffffff);
}

int _text(String? a, String? b) =>
    (a ?? '').toLowerCase().compareTo((b ?? '').toLowerCase());

Iterable<String?> tagNames(String? value) {
  if (value == null) return const [null];
  if (!value.contains(';')) {
    final name = value.trim();
    return [name.isEmpty ? null : name];
  }
  // Only split explicit tag boundaries. Commas and slashes can be part of a name.
  final labels = <String, String>{};
  for (final part in value.split(';')) {
    final name = part.trim();
    if (name.isNotEmpty) labels.putIfAbsent(name.toLowerCase(), () => name);
  }
  return labels.isEmpty ? const [null] : labels.values;
}
