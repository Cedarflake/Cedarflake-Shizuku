import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../domain/library_browse.dart';
import '../domain/library_snapshot.dart';
import 'library_controller.dart';

abstract interface class LibrarySortStore {
  LibrarySort? load(LibrarySection section);
  bool save(LibrarySection section, LibrarySort sort);
}

enum BrowseDestination {
  home,
  library,
  folders,
  favorites,
  playlists;

  bool get personal => this == home || this == favorites || this == playlists;
}

class _SearchState {
  String text = '';
  final route = <LibraryGroup>[];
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

  final LibraryController _library;
  final LibrarySortStore? _preferences;
  late LibrarySnapshot _catalog;
  final _orders = <LibrarySection, LibrarySort>{};
  // At most one grouping per tab for the current catalog. Search and detail
  // results are transient, including every folder visited.
  final _groups = <LibrarySection, LibraryResults>{};
  static const _workerThreshold = 512;
  final _locations = <LibrarySection, List<LibraryGroup>>{};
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
  LibrarySection get section => switch (_destination) {
    BrowseDestination.folders => LibrarySection.folders,
    BrowseDestination.library => _libraryTab,
    _ => LibrarySection.songs,
  };
  String get text => _search.text;
  bool get searching => text.isNotEmpty;
  List<LibraryGroup> get path => searching
      ? _search.route
      : _destination.personal
      ? const []
      : (_locations[section] ?? const []);
  LibraryGroup? get current => path.lastOrNull;
  LibrarySection get searchType => _search.type;

  // At the root both choices query the same catalog, but the menu still
  // reflects the user's choice. Result details never become the search origin.
  LibraryGroup? get _searchOrigin =>
      _destination.personal ? null : _locations[section]?.lastOrNull;
  bool get searchCurrent => _search.currentOnly ?? (_searchOrigin == null);
  LibraryGroup? get searchScope => searchCurrent ? _searchOrigin : null;
  LibrarySection get sortScope =>
      current?.key.section ?? (searching ? searchType : section);
  LibrarySort get sort => _orders[sortScope]!;
  List<SourceSummary> get sources =>
      [..._library.snapshot.sources]..sort(sort.compareSources);

  LibrarySelection? selectAll({required bool shuffle}) => loading || failed
      ? null
      : results.selectAll(shuffle: shuffle, origin: current?.title);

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
    assert(tab != LibrarySection.folders);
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
        : _locations.putIfAbsent(section, () => []);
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
    if (source == null || !p.windows.isWithin(source.path, track.path)) {
      return null;
    }
    final folder = p.windows.dirname(track.path);
    final here = current?.key;
    if (here?.sourceId == source.id &&
        p.windows.equals(here!.directory!, folder)) {
      return null;
    }

    // Restore the entire breadcrumb trail, even when jumping between sources.
    LibraryGroup group(String path) =>
        LibraryGroup(folderKey(source.id, path), p.windows.basename(path));
    final route = [group(source.path)];
    if (!p.windows.equals(source.path, folder)) {
      final relative = p.windows.relative(folder, from: source.path);
      var path = source.path;
      for (final name in p.windows.split(relative)) {
        path = p.windows.join(path, name);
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
    _refresh();
    return saved;
  }

  void retry() => _refresh();

  LibraryResults? _reuse(LibraryQuery query) {
    if (searching) return null;
    final root = _groups[query.section];
    if (query.isRoot) return root;
    final ids = root?.albumTrackIds[query.group];
    if (ids == null || ids.length >= _workerThreshold) return null;
    final tracks = _library.lists.ordered(ids)..sort(query.sort.compareTracks);
    return LibraryResults(songs: tracks);
  }

  void _publish(LibraryQuery query, LibraryResults value) {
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
    if (_destination.personal && !searching) {
      results = const LibraryResults();
      loading = false;
      notifyListeners();
      return;
    }
    final query = _query;
    final cached = _reuse(query);
    final simple =
        query.isRoot &&
        (section == LibrarySection.folders ||
            (section == LibrarySection.songs &&
                sort.order == TrackOrder.title &&
                !sort.descending));
    if (cached != null || simple || _catalog.total < _workerThreshold) {
      _publish(query, cached ?? query.evaluate(_catalog));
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
          final value = await compute(_project, (
            query,
            _catalog,
          ), debugLabel: 'Library query');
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

LibraryResults _project((LibraryQuery, LibrarySnapshot) input) =>
    input.$1.evaluate(input.$2);
