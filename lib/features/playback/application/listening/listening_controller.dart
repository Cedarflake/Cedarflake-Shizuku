import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../audio/song_identity.dart';
import '../../domain/listening_details.dart';
import '../../domain/playback_state.dart';
import '../playback_controller.dart';

abstract interface class ListeningDetailsReader {
  Future<ListeningDetails> read(PlaybackTrack track);
}

abstract interface class LyricOffsetStore {
  Duration? read(String key);
  bool save(String key, Duration offset);
}

class ListeningController extends ChangeNotifier {
  ListeningController(this._playback, this._reader, this._offsets) {
    _playback.controls.addListener(_trackChanged);
    _trackChanged();
  }
  final PlaybackController _playback;
  final ListeningDetailsReader _reader;
  final LyricOffsetStore _offsets;
  PlaybackTrack? _track;
  SongIdentity? _identity;
  ListeningDetails _details = const ListeningDetails();
  Duration _offset = Duration.zero;
  bool _loading = false;
  bool _saveFailed = false;
  bool _offsetEdited = false;
  bool _closed = false;
  int _revision = 0;
  Future<void>? _work;

  ListeningDetails get details => _details;
  Duration get offset => _offset;
  bool get loading => _loading;
  bool get offsetSaveFailed => _saveFailed;

  void _trackChanged() {
    final track = _playback.snapshot.track;
    if (identical(track, _track)) return;
    _track = track;
    _revision++;
    _details = const ListeningDetails();
    _offsetEdited = false;
    _identity = track == null
        ? null
        : track.identity ?? SongIdentity.external(track.path);
    final identity = _identity;
    _offset = identity == null ? Duration.zero : _readOffset(identity);
    _saveFailed = false;
    _loading = track != null && !track.unavailable;
    notifyListeners();
    _schedule();
  }

  /// A file can start playing before its catalog entry becomes available.
  /// A manual adjustment made in the meantime wins, including an explicit zero.
  void bindIdentity(PlaybackTrack track, SongIdentity identity) {
    if (_closed || !identical(track, _track) || track.identity != null) return;
    _identity = identity;
    if (_offsetEdited) {
      setOffset(_offset);
      return;
    }
    final restored = _readOffset(identity);
    if (restored == _offset) return;
    _offset = restored;
    notifyListeners();
  }

  Duration _readOffset(SongIdentity identity) {
    final saved = _offsets.read(identity.key);
    if (saved != null) return saved;
    final legacy = identity.legacyKey;
    return legacy == null
        ? Duration.zero
        : _offsets.read(legacy) ?? Duration.zero;
  }

  void retry() {
    if (_closed || _track == null) return;
    if (_saveFailed) {
      setOffset(_offset);
      if (!_details.lyricsUnavailable) return;
    }
    _revision++;
    _loading = true;
    notifyListeners();
    _schedule();
  }

  void setOffset(Duration value) {
    final identity = _identity;
    if (_closed || identity == null) return;
    _offsetEdited = true;
    _offset = Duration(milliseconds: value.inMilliseconds.clamp(-60000, 60000));
    _saveFailed = !_offsets.save(identity.key, _offset);
    notifyListeners();
  }

  void _schedule() {
    if (_closed || _work != null || !_loading) return;
    _work = _load().whenComplete(() {
      _work = null;
      if (!_closed && _loading) _schedule();
    });
  }

  Future<void> _load() async {
    final revision = _revision;
    final track = _track;
    if (track == null) return;
    ListeningDetails result;
    try {
      result = await _reader.read(track);
    } catch (_) {
      result = const ListeningDetails(lyricsUnavailable: true);
    }
    if (_closed || revision != _revision) return;
    _details = result;
    _loading = false;
    notifyListeners();
  }

  Future<void> retire() async {
    if (!_closed) {
      _closed = true;
      _playback.controls.removeListener(_trackChanged);
      _revision++;
    }
    await _work;
  }

  @override
  void dispose() {
    unawaited(retire());
    super.dispose();
  }
}
