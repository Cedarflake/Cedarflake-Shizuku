import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';

import '../../domain/listening_progress.dart';

abstract interface class ListeningStore {
  Future<void> recordListening(ListeningEvent event);
}

/// Writes only qualification events, in listening order. A reconnection
/// retries the head first and SQLite makes an uncertain delivery idempotent.
class ListeningHistory {
  final _pending = ListQueue<ListeningEvent>();
  ListeningStore? _store;
  Future<void>? _work;
  bool _closed = false;

  void connect(ListeningStore store) {
    if (_closed) return;
    _store = store;
    _schedule();
  }

  void record(ListeningEvent event) {
    if (_closed) return;
    if (_pending.length == 256) {
      debugPrint('Listening history unavailable, backlog full.');
      return;
    }
    _pending.addLast(event);
    _schedule();
  }

  void _schedule() {
    if (_store == null || _pending.isEmpty) return;
    _work ??= Future<void>.microtask(_save);
  }

  Future<void> _save() async {
    try {
      while (_pending.isNotEmpty) {
        final store = _store!;
        try {
          await store.recordListening(_pending.first);
          _pending.removeFirst();
        } catch (error) {
          if (store != _store) continue;
          debugPrint('Listening history unavailable: ${error.runtimeType}');
          break;
        }
      }
    } finally {
      _work = null;
    }
  }

  Future<void> close() async {
    _closed = true;
    await _work;
    _schedule();
    await _work;
    _store = null;
    _pending.clear();
  }
}
