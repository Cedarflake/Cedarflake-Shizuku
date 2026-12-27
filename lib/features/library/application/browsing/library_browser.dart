import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../../playback/domain/playback_queue.dart';
import '../../domain/library_browse.dart';
import '../../domain/library_snapshot.dart';
import '../library_read_model.dart';
import '../ports/library_sort_store.dart';

typedef LibraryBrowserFactory = LibraryBrowser Function(
  LibraryReadModel library,
);

enum BrowseDestination {
  home,
  library,
  favorites,
  playlists;

  bool get personal => this != library;
}

class _SearchState {
  String text = '';
  final route = <LibraryGroup>[];
  List<LibraryGroup> albums = const [];
  LibrarySection type = LibrarySection.songs;
  bool? currentOnly;
}

class LibraryBrowser extends ChangeNotifier {
  LibraryBrowser(this._library, this._preferences) {
    for (final section in LibrarySection.values) {
      _orders[section] =
          _preferences?.load(section) ??
          (
            order: section == LibrarySection.albums
                ? TrackOrder.sequence
                : TrackOrder.title,
            descending: false,
          );
    }
    _catalog = _library.snapshot;
    _library.addListener(_updateCatalog);
    _refresh();
  }

  final LibraryReadModel _library;
  final LibrarySortStore? _preferences;
  late LibrarySnapshot _catalog;
  final _orders = <LibrarySection, LibrarySort>{};
  // At most one grouping per tab for the current catalog. Search and detail
  // results are transient, including every folder visited.
  final _groups = <LibrarySection, LibraryResults>{};
  static const _workerThreshold = 512;
  final _locations = <LibrarySection, List<LibraryGroup>>{};
  // Following a tag from Favorites must not replace the Songs tab's location.
  final _personalPath = <LibraryGroup>[];
  LibrarySection _libraryTab = LibrarySection.songs;
  BrowseDestination _destination = BrowseDestination.library;
  _SearchState _search = _SearchState();
  Timer? _typing;
  bool _disposed = false;
  bool _working = false;
  int _revision = 0;
  bool loading = false;
  bool failed = false;
  LibraryResults results = const LibraryResults();

  BrowseDestination get destination => _destination;
  LibrarySection get section =>
      _destination.personal ? LibrarySection.songs : _libraryTab;
  String get text => _search.text;
  bool get searching => text.isNotEmpty;
  List<LibraryGroup>? get _browsePath =>
      _destination.personal ? _personalPath : _locations[section];
  List<LibraryGroup> get path =>
      searching ? _search.route : _browsePath ?? const [];
  LibraryGroup? get current => path.lastOrNull;
  LibrarySection get searchType => _search.type;

  // At the root both choices query the same catalog, but the menu still
  // reflects the user's choice. Result details never become the search origin.
  LibraryGroup? get _searchOrigin => _browsePath?.lastOrNull;
  bool get searchCurrent => _search.currentOnly ?? (_searchOrigin == null);
  LibraryGroup? get searchScope => searchCurrent ? _searchOrigin : null;
  LibrarySection get sortScope =>
      current?.key.section ?? (searching ? searchType : section);
  LibrarySort get sort => _orders[sortScope]!;

  List<LibraryGroup> get albumShelf => searching
      ? _search.albums
      : _groups[LibrarySection.albums]?.groups ?? const [];

  List<TrackSummary> albumTracks(CollectionKey key) {
    final ids = _groups[LibrarySection.albums]?.albumTrackIds[key];
    return ids == null ? const [] : _library.lists.ordered(ids);
  }

  // Turning a record in the detail pane replaces the album, not the route.
  // Back still leads directly to the same album grid.
  void changeAlbum(LibraryGroup album) {
    if (loading ||
        failed ||
        current?.key.section != LibrarySection.albums ||
        !albumShelf.contains(album) ||
        current?.key == album.key) {
      return;
    }
    path.last = album;
    _refresh();
  }

  QueueSource? get playbackSource {
    final group = current;
    return group == null
        ? null
        : LibrarySources.group(
            group.key,
            scope: searching ? searchScope?.key : null,
          );
  }

  LibrarySelection? selectAll({required bool shuffle}) => loading || failed
      ? null
      : results.selectAll(
          shuffle: shuffle,
          origin: current?.title,
          source: playbackSource,
        );

  void filterSearch({LibrarySection? type, bool? currentOnly}) {
    final next = type ?? searchType;
    final local = currentOnly ?? searchCurrent;
    if (next == searchType && local == searchCurrent) return;
    final previousScope = searchScope;
    final typeChanged = next != searchType;
    _search.type = next;
    _search.currentOnly = local;
    if (searching && (typeChanged || previousScope != searchScope)) {
      _search.route.clear();
      _refresh();
    } else {
      notifyListeners();
    }
  }

  void _updateCatalog() {
    final next = _library.snapshot;
    if (identical(_catalog.tracks, next.tracks) &&
        listEquals(
          _catalog.sources
              .map(
                (s) => (s.id, s.path, s.state == SourceScanState.unavailable),
              )
              .toList(),
          next.sources
              .map(
                (s) => (s.id, s.path, s.state == SourceScanState.unavailable),
              )
              .toList(),
        )) {
      return;
    }
    final oldSources = _catalog.sources;
    _catalog = next;
    _groups.clear();
    _search.albums = const [];
    for (final route in [_search.route, ..._locations.values]) {
      final id = route.firstOrNull?.key.sourceId;
      if (id != null &&
          !next.sources.any(
            (s) =>
                s.id == id &&
                oldSources.any((old) => old.id == id && old.path == s.path),
          )) {
        route.clear();
      }
    }
    _refresh();
  }

  void navigate(BrowseDestination destination) {
    if (_destination == destination) return;
    _destination = destination;
    _personalPath.clear();
    _search = _SearchState();
    _refresh();
  }

  void resetSearch() {
    final hadQuery = searching;
    _search = _SearchState();
    if (hadQuery) {
      _refresh();
    } else {
      notifyListeners();
    }
  }

  void selectTab(LibrarySection tab) {
    assert(_destination == BrowseDestination.library && !searching);
    if (section == tab) return;
    _search.currentOnly = null;
    _libraryTab = tab;
    _refresh();
  }

  void search(String value) {
    final next = value.trim();
    if (text == next) return;
    _search.text = next;
    _search.route.clear();
    _refresh(debounce: searching);
  }

  void open(LibraryGroup group) {
    if (!searching) _search.currentOnly = null;
    final route = searching
        ? _search.route
        : _browsePath ?? _locations.putIfAbsent(section, () => []);
    route.add(group);
    _refresh();
  }

  List<LibraryGroup>? playingFolder(LibraryTrackReference? song) {
    if (section != LibrarySection.folders ||
        searching ||
        loading ||
        failed ||
        song == null) {
      return null;
    }
    final id = song.id;
    final track = id == null
        ? _library.trackByPath(song.path)
        : _library.trackById(id);
    if (track == null) return null;
    final source = _catalog.sources
        .where((s) => s.id == track.sourceId)
        .firstOrNull;
    if (source == null || !p.isWithin(source.path, track.path)) {
      return null;
    }
    final folder = p.dirname(track.path);
    final here = current?.key;
    if (here?.sourceId == source.id && p.equals(here!.directory!, folder)) {
      return null;
    }

    // Restore the entire breadcrumb trail, even when jumping between sources.
    LibraryGroup group(String path) =>
        LibraryGroup(folderKey(source.id, path), p.basename(path));
    final route = [group(source.path)];
    if (!p.equals(source.path, folder)) {
      final relative = p.relative(folder, from: source.path);
      var path = source.path;
      for (final name in p.split(relative)) {
        path = p.join(path, name);
        route.add(group(path));
      }
    }
    return route;
  }

  void openPlayingFolder(List<LibraryGroup> route) {
    _search.currentOnly = null;
    _locations[LibrarySection.folders] = route;
    _refresh();
  }

  void backTo(int depth) {
    final route = path;
    if (depth < 0 || depth >= route.length) return;
    if (!searching) _search.currentOnly = null;
    route.removeRange(depth, route.length);
    _refresh();
  }

  bool reorder(LibrarySort order) {
    final target = sortScope;
    final saved = _preferences?.save(target, order) ?? true;
    _orders[target] = order;
    _groups.remove(target);
    if (target == LibrarySection.albums) _search.albums = const [];
    _refresh();
    return saved;
  }

  void retry() => _refresh();

  LibraryResults? _reuse(LibraryQuery query) {
    if (searching) return null;
    final root = _groups[query.group?.section ?? query.section];
    if (query.isRoot) return root;
    final ids = root?.albumTrackIds[query.group];
    if (ids == null || ids.length >= _workerThreshold) return null;
    final tracks = _library.lists.ordered(ids);
    return LibraryResults(songs: tracks);
  }

  _ProjectionInput _request(LibraryQuery query) => (
    query: query,
    catalog: _catalog,
    rebuildShelf:
        query.group?.section == LibrarySection.albums && albumShelf.isEmpty,
  );

  void _publish(LibraryQuery query, _Projection projection) {
    final (value, shelf) = projection;
    if (query.isSearch) {
      _search.albums = query.section == LibrarySection.albums
          ? value.groups
          : const [];
    } else if (shelf != null) {
      if (searching) {
        _search.albums = shelf.groups;
      } else {
        _groups[LibrarySection.albums] = shelf;
      }
    }
    if (query.isRoot && value.groups.isNotEmpty) {
      _groups[query.section] = value;
    }
    results = value;
    loading = false;
  }

  void _refresh({bool debounce = false}) {
    _typing?.cancel();
    _typing = null;
    _revision++;
    failed = false;
    if (_destination.personal && !searching && _personalPath.isEmpty) {
      results = const LibraryResults();
      loading = false;
      notifyListeners();
      return;
    }
    final query = _query;
    final cached = _reuse(query);
    final simple =
        query.isRoot &&
        section == LibrarySection.songs &&
        sort.order == TrackOrder.title &&
        !sort.descending;
    if (cached != null || simple || _catalog.total < _workerThreshold) {
      _publish(
        query,
        cached == null ? _project(_request(query)) : (cached, null),
      );
    } else {
      loading = true;
      if (debounce) {
        _typing = Timer(const Duration(milliseconds: 85), () {
          _typing = null;
          unawaited(_evaluate());
        });
      } else {
        unawaited(_evaluate());
      }
    }
    notifyListeners();
  }

  LibraryQuery get _query => LibraryQuery(
    searching ? searchType : section,
    sort,
    group: current?.key,
    search: text,
    scope: searching ? searchScope?.key : null,
  );

  // One running projection and the latest request. A slow query cannot overwrite a newer view.
  Future<void> _evaluate() async {
    if (_working) return;
    _working = true;
    try {
      while (!_disposed && loading && _typing == null) {
        final revision = _revision;
        try {
          final query = _query;
          final value = await compute(
            _project,
            _request(query),
            debugLabel: 'Library query',
          );
          if (_disposed || revision != _revision) continue;
          _publish(query, value);
        } catch (_) {
          if (_disposed || revision != _revision) continue;
          failed = true;
          loading = false;
        }
        notifyListeners();
      }
    } finally {
      _working = false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _typing?.cancel();
    _library.removeListener(_updateCatalog);
    super.dispose();
  }
}

typedef _ProjectionInput = ({
  LibraryQuery query,
  LibrarySnapshot catalog,
  bool rebuildShelf,
});
typedef _Projection = (LibraryResults, LibraryResults?);

_Projection _project(_ProjectionInput input) {
  final result = input.query.evaluate(input.catalog);
  // Catalog and sort changes invalidate the album index even when a detail
  // pane is open. Refresh its neighbors under the same revision as the rows.
  final shelf = input.rebuildShelf
      ? LibraryQuery(
          LibrarySection.albums,
          input.query.sort,
          search: input.query.search,
          scope: input.query.scope,
        ).evaluate(input.catalog)
      : null;
  return (result, shelf);
}
