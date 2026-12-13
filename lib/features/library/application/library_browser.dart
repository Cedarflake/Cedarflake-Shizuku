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
  final _locations = <LibrarySection, List<LibraryGroup>>{};
  final _searchRoute = <LibraryGroup>[];
  LibrarySection _section = LibrarySection.songs;
  String _text = '';
  Timer? _typing;
  bool _disposed = false;
  bool _working = false;
  int _revision = 0;
  bool loading = false;
  bool failed = false;
  LibraryResults results = const LibraryResults();

  LibrarySection get section => _section;
  String get text => _text;
  bool get searching => _text.isNotEmpty;
  List<LibraryGroup> get path =>
      searching ? _searchRoute : (_locations[_section] ?? const []);
  LibraryGroup? get current => path.lastOrNull;
  LibrarySection get sortScope =>
      current?.key.section ?? (searching ? LibrarySection.songs : _section);
  LibrarySort get sort => _orders[sortScope]!;
  final expandedSections = <LibrarySection>{};
  void expand(LibrarySection section) {
    expandedSections.add(section);
    notifyListeners();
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
    for (final route in [_searchRoute, ..._locations.values]) {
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

  void select(LibrarySection section) {
    if (_section == section && !searching) return;
    _section = section;
    _text = '';
    _searchRoute.clear();
    _refresh();
  }

  void search(String value) {
    final next = value.trim();
    if (_text == next) return;
    _text = next;
    expandedSections.clear();
    _searchRoute.clear();
    _refresh(debounce: searching);
  }

  void open(LibraryGroup group) {
    final route = searching
        ? _searchRoute
        : _locations.putIfAbsent(_section, () => []);
    route.add(group);
    _refresh();
  }

  List<LibraryGroup>? playingFolder(LibraryTrackReference? song) {
    if (_section != LibrarySection.folders ||
        searching ||
        loading ||
        failed ||
        song == null) {
      return null;
    }
    final id = song.id;
    final track = id == null
        ? _catalog.tracks
              .where((t) => p.windows.equals(t.path, song.path))
              .firstOrNull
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
    _locations[LibrarySection.folders] = route;
    _refresh();
  }

  void backTo(int depth) {
    final route = path;
    if (depth < 0 || depth >= route.length) return;
    route.removeRange(depth, route.length);
    _refresh();
  }

  bool reorder(LibrarySort order) {
    final target = sortScope;
    final saved = _preferences?.save(target, order) ?? true;
    _orders[target] = order;
    _refresh();
    return saved;
  }

  void retry() => _refresh();

  void _refresh({bool debounce = false}) {
    _typing?.cancel();
    _typing = null;
    _revision++;
    failed = false;
    final simple =
        !searching &&
        current == null &&
        (_section == LibrarySection.folders ||
            (_section == LibrarySection.songs &&
                sort.order == TrackOrder.title &&
                !sort.descending));
    if (simple || _catalog.total < 512) {
      results = _query.evaluate(_catalog);
      loading = false;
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

  LibraryQuery get _query =>
      LibraryQuery(_section, sort, group: current?.key, search: _text);

  // One running projection and the latest request. A slow query cannot overwrite a newer view.
  Future<void> _evaluate() async {
    if (_working) return;
    _working = true;
    try {
      while (!_disposed && loading && _typing == null) {
        final revision = _revision;
        try {
          final value = await compute(_project, (
            _query,
            _catalog,
          ), debugLabel: 'Library query');
          if (_disposed || revision != _revision) continue;
          results = value;
        } catch (_) {
          if (_disposed || revision != _revision) continue;
          failed = true;
        }
        loading = false;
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
