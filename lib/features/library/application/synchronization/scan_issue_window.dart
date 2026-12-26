import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../domain/library_snapshot.dart';

/// A dialog can jump directly to any row without loading all preceding paths.
class ScanIssueWindow extends ChangeNotifier {
  ScanIssueWindow(ScanIssuePage first, this._read)
    : _total = first.total,
      _pages = {first.number: first.items};

  final Future<ScanIssuePage> Function(int page) _read;
  final Map<int, List<ScanIssue>> _pages;
  int _total;
  int get total => _total;
  int _visible = 0;
  int _wanted = 0;
  int _generation = 0;
  bool _loading = false;
  bool _paused = false;
  bool _failed = false;
  bool get failed => _failed;

  ScanIssue? itemAt(int index) {
    if (index >= total) return null;
    final page = index ~/ ScanIssuePage.size;
    final offset = index % ScanIssuePage.size;
    _visible = page;
    final rows = _pages[page];
    if (rows == null) {
      _request(page);
      return null;
    }
    if (offset >= ScanIssuePage.size - 8) {
      _request(page + 1);
    } else if (offset < 8) {
      _request(page - 1);
    }
    return rows[offset];
  }

  void _request(int page) {
    if (_paused ||
        failed ||
        page < 0 ||
        page * ScanIssuePage.size >= total ||
        _pages.containsKey(page)) {
      return;
    }
    _wanted = page;
    if (_loading) return;
    _loading = true;
    // Coalesce all rows built during a scrollbar jump into one worker request.
    final generation = _generation;
    scheduleMicrotask(() {
      if (generation == _generation) unawaited(_load(_wanted, generation));
    });
  }

  void pause() {
    _generation++;
    _paused = true;
  }

  Future<void> reload() {
    _paused = false;
    _loading = true;
    _failed = false;
    return _load(_visible, ++_generation, refresh: true);
  }

  Future<void> _load(int number, int generation, {bool refresh = false}) async {
    try {
      final page = await _read(number);
      if (generation != _generation) return;
      if (refresh || page.total != total) _pages.clear();
      _total = page.total;
      _pages.removeWhere((key, _) => (key - page.number).abs() > 1);
      _pages[page.number] = page.items;
    } catch (_) {
      if (generation == _generation) _failed = true;
    } finally {
      if (generation == _generation) {
        _loading = false;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    pause();
    super.dispose();
  }
}
