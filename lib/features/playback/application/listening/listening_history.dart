import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';

import '../../domain/listening_progress.dart';
import 'listening_write_retry.dart';

abstract interface class ListeningStore {
  Future<void> recordListening(ListeningEvent event);
}

/// Writes only qualification events, in listening order. A reconnection
/// retries the head first and SQLite makes an uncertain delivery idempotent.
class ListeningHistory {
  final _pending = ListQueue<ListeningEvent>();
  final _retry = ListeningWriteRetry();
  ListeningStore? _store;
  Future<void>? _work;
  Future<void>? _closing;
  bool _closed = false;

  Iterable<String> get pendingTokens => _pending.map((e) => e.token).nonNulls;

  void connect(ListeningStore store) {
    if (_closed) return;
    _store = store;
    _retry.reset();
    _schedule();
  }

  void record(ListeningEvent event) {
    if (_closed) return;
    if (_pending.length == 256) {
      debugPrint('Listening history unavailable, backlog full.');
    } else {
      _pending.addLast(event);
    }
    // Even a full queue can wake up after the store becomes writable again.
    _schedule();
  }

  void _schedule() {
    if (_store == null || _pending.isEmpty || _retry.waiting) return;
    _work ??= Future<void>.microtask(_save);
  }

  Future<void> _save() async {
    try {
      while (_pending.isNotEmpty) {
        final store = _store!;
        try {
          await store.recordListening(_pending.first);
          _pending.removeFirst();
          _retry.reset();
        } catch (error) {
          if (!identical(store, _store)) continue;
          debugPrint('Listening history unavailable: ${error.runtimeType}');
          if (!_closed) _retry.schedule(_schedule);
          break;
        }
      }
    } finally {
      _work = null;
    }
  }

  Future<void> close() => _closing ??= _close();

  Future<void> _close() async {
    _closed = true;
    _retry.reset();
    await _work;
    _schedule();
    await _work;
    _store = null;
    _pending.clear();
  }
}
