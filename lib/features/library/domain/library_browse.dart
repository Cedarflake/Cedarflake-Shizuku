import 'package:path/path.dart' as p;

import 'library_snapshot.dart';

typedef LibraryTrackReference = ({int? id, String path});

typedef LibrarySelection = ({
  List<TrackSummary> tracks,
  TrackSummary selected,
  bool? shuffle,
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

class LibraryGroup {
  LibraryGroup(this.key, this.title);
  final CollectionKey key;
  final String? title;
  String? artwork;
  String? artist;
  int count = 0;
  bool unavailable = true;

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

class LibraryResults {
  const LibraryResults({
    this.songs = const [],
    this.descendants = const [],
    this.groups = const [],
  });
  final List<TrackSummary> songs;
  final List<TrackSummary> descendants;
  final List<LibraryGroup> groups;
  bool get empty => songs.isEmpty && groups.isEmpty;
}

class LibraryQuery {
  const LibraryQuery(this.section, this.sort, {this.group, this.search = ''});
  final LibrarySection section;
  final LibrarySort sort;
  final CollectionKey? group;
  final String search;

  bool get isSearch => search.isNotEmpty && group == null;
  bool get isRoot => group == null && !isSearch;
  bool get isFolder => group?.section == LibrarySection.folders;

  LibraryResults evaluate(LibrarySnapshot catalog) {
    if (isRoot && section == LibrarySection.folders) {
      return const LibraryResults();
    }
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
    final folder = isFolder ? group!.directory : null;
    final folderPrefix = folder == null
        ? null
        : (folder.endsWith(p.windows.separator)
                  ? folder
                  : folder + p.windows.separator)
              .toLowerCase();
    for (final track in catalog.tracks) {
      if (folderPrefix != null) {
        if (track.sourceId != group!.sourceId ||
            !track.path.toLowerCase().startsWith(folderPrefix)) {
          continue;
        }
        descendants.add(track);
        final separator = track.path.indexOf(
          p.windows.separator,
          folderPrefix.length,
        );
        if (separator == -1) {
          songs.add(track);
        } else {
          final path = track.path.substring(0, separator);
          final key = folderKey(track.sourceId, path);
          (groups[key] ??= LibraryGroup(
            key,
            p.windows.basename(path),
          )).add(track);
        }
        continue;
      }
      if (isSearch) {
        if (matches(
          [
            track.title,
            track.artist,
            track.album,
            track.albumArtist,
            track.genre,
            p.windows.basename(track.path),
          ].whereType<String>().join(' '),
        )) {
          songs.add(track);
        }
      } else if (section == LibrarySection.songs && group == null) {
        songs.add(track);
        continue;
      }

      void consider(LibrarySection type, String? name, [String? directory]) {
        if (isSearch && !matches(name)) return;
        final key = (
          section: type,
          name: name?.toLowerCase(),
          directory: directory,
          sourceId: null,
        );
        if (group != null) {
          if (key == group) songs.add(track);
        } else {
          (groups[key] ??= LibraryGroup(key, name)).add(track);
        }
      }

      final kind = group?.section ?? section;
      if (isSearch || kind == LibrarySection.albums) {
        consider(
          LibrarySection.albums,
          track.album,
          p.windows.dirname(track.path),
        );
      }
      if (isSearch || kind == LibrarySection.artists) {
        for (final artist in _credits(track.artist)) {
          consider(LibrarySection.artists, artist);
        }
      }
      if (isSearch || kind == LibrarySection.genres) {
        for (final genre in _credits(track.genre)) {
          consider(LibrarySection.genres, genre);
        }
      }
    }
    if (isSearch) {
      final roots = {
        for (final source in catalog.sources) source.id: source.path,
      };
      final known = <String>{};
      for (final source in catalog.sources) {
        final label = p.windows.basename(source.path);
        if (matches(label)) {
          final key = folderKey(source.id, source.path);
          groups[key] = LibraryGroup(key, label)
            ..unavailable = source.state == SourceScanState.unavailable;
        }
      }
      // Include intermediate directories even if every song lives in a subfolder.
      for (final track in catalog.tracks) {
        final root = roots[track.sourceId];
        if (root == null) continue;
        var path = p.windows.dirname(track.path);
        while (path != root &&
            known.add(path) &&
            p.windows.isWithin(root, path)) {
          final title = p.windows.basename(path);
          if (matches(title)) {
            final key = folderKey(track.sourceId, path);
            groups[key] = LibraryGroup(key, title)..unavailable = false;
          }
          path = p.windows.dirname(path);
        }
      }
    }
    final listing = groups.values.toList();
    listing.sort((a, b) {
      final section = a.key.section.index.compareTo(b.key.section.index);
      if (section != 0) return section;
      if ((a.title == null) != (b.title == null)) {
        return a.title == null ? 1 : -1;
      }
      final name = _text(a.title, b.title);
      final result = name != 0 ? name : _text(a.key.directory, b.key.directory);
      return sort.descending ? -result : result;
    });
    songs.sort(_compare);
    descendants.sort(_compare);
    return LibraryResults(
      songs: songs,
      groups: listing,
      descendants: descendants,
    );
  }

  int _compare(TrackSummary a, TrackSummary b) {
    final value = switch (sort.order) {
      TrackOrder.title => 0,
      TrackOrder.artist => _text(a.artist, b.artist),
      TrackOrder.album => _text(a.album, b.album),
      TrackOrder.duration => (a.durationMs ?? 0).compareTo(b.durationMs ?? 0),
      TrackOrder.sequence => _sequence(a, b),
    };
    final byTitle = value != 0 ? value : _text(a.title, b.title);
    final stable = byTitle != 0 ? byTitle : a.id.compareTo(b.id);
    return sort.descending ? -stable : stable;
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

Iterable<String?> _credits(String? value) {
  if (value == null) return const [null];
  // Only split explicit tag boundaries. Commas and slashes can be part of a name.
  final labels = <String, String>{};
  for (final part in value.split(';')) {
    final name = part.trim();
    if (name.isNotEmpty) labels.putIfAbsent(name.toLowerCase(), () => name);
  }
  return labels.isEmpty ? const [null] : labels.values;
}
