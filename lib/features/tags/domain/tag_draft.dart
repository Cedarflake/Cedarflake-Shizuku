import 'dart:typed_data';

import 'song_tags.dart';

/// Indices stay tied to the visible order captured when the editor opened.
/// Skips and retries never renumber the remaining songs.
class TagDraft {
  TagDraft(List<TagDocument?> inputs) : originals = List.unmodifiable(inputs) {
    final editable = originals.whereType<TagDocument>();
    final first = editable.firstOrNull;
    for (final field in TagField.values) {
      if (editable.any((doc) => doc[field] != first?[field])) {
        _mixed.add(field);
      } else {
        _common[field] = first?[field];
      }
    }
    hadArtwork = editable.any((doc) => doc.artworkKey != null);
  }

  final List<TagDocument?> originals;
  final _common = <TagField, String?>{};
  final _mixed = <TagField>{};
  final _changes = <TagField, String?>{};
  final _finished = <int>{};
  late final bool hadArtwork;
  String? _coverKey;
  bool _coverChanged = false;
  Uint8List? _artwork;
  bool _number = false;
  String _first = '1';
  Map<int, TagPatch>? _pending;

  bool get batch => originals.length > 1;
  bool get numbered => _number;
  String get first => _first;
  bool get coverChanged => _coverChanged;
  Uint8List? get artwork => _artwork;
  bool get hasArtwork => _coverChanged ? _artwork != null : hadArtwork;

  bool mixed(TagField field) => _mixed.contains(field);
  bool changed(TagField field) => _changes.containsKey(field);
  bool cleared(TagField field) => changed(field) && _changes[field] == null;
  bool finished(int index) => _finished.contains(index);
  String? text(TagField field) =>
      changed(field) ? _changes[field] : _common[field];

  void setText(TagField field, String raw) {
    if (batch &&
        const {
          TagField.title,
          TagField.lyrics,
          TagField.track,
        }.contains(field)) {
      return;
    }
    final value = field == TagField.lyrics ? raw : raw.trim();
    if (value.trim().isEmpty) {
      // Erasing an in-progress batch replacement restores each original.
      // Clearing every value requires the explicit Clear action.
      if (batch) {
        undo(field);
      } else {
        clear(field);
      }
    } else if (!mixed(field) && value == _common[field]) {
      undo(field);
    } else {
      _changes[field] = value;
    }
    _pending = null;
  }

  void clear(TagField field) {
    if (batch &&
        const {
          TagField.title,
          TagField.lyrics,
          TagField.track,
        }.contains(field)) {
      return;
    }
    if (mixed(field) || _common[field] != null) {
      _changes[field] = null;
    } else {
      _changes.remove(field);
    }
    _pending = null;
  }

  void undo(TagField field) {
    _changes.remove(field);
    _pending = null;
  }

  void cover(Uint8List? bytes, String? digest) {
    assert((bytes == null) == (digest == null));
    _coverChanged = originals.whereType<TagDocument>().any(
      (d) => d.artworkKey != digest,
    );
    _artwork = _coverChanged ? bytes : null;
    _coverKey = _coverChanged ? digest : null;
    _pending = null;
  }

  void undoCover() {
    _coverChanged = false;
    _artwork = null;
    _coverKey = null;
    _pending = null;
  }

  void numbering({bool? enabled, String? start}) {
    if (!batch) return;
    _number = enabled ?? _number;
    _first = start?.trim() ?? _first;
    _pending = null;
  }

  int? get _start {
    if (!_number || TagField.track.validate(_first) != null) return null;
    final n = int.parse(_first);
    return n + originals.length - 1 > 999999 ? null : n;
  }

  ({TagField field, TagFailure error})? get invalid {
    for (final field in _changes.entries) {
      final value = field.value;
      if (value == null) continue;
      if (field.key.validate(value) case final error?) {
        return (field: field.key, error: error);
      }
    }
    if (_number && _start == null) {
      return (field: TagField.track, error: TagFailure.invalid);
    }
    return null;
  }

  Map<int, TagPatch> get pending => _pending ??= _diff();

  int get fieldCount {
    final fields = <TagField>{};
    var cover = false;
    for (final patch in pending.values) {
      fields.addAll(patch.values.keys);
      cover |= patch.artwork != null || patch.removeArtwork;
    }
    return fields.length + (cover ? 1 : 0);
  }

  Map<int, TagPatch> _diff() {
    final next = <int, TagPatch>{};
    final start = _start;
    if (_changes.isEmpty && start == null && !_coverChanged) return next;
    for (final (index, doc) in originals.indexed) {
      if (doc == null || finished(index)) continue;
      final number = start == null ? null : (start + index).toString();
      final updates = {
        for (final change in _changes.entries)
          if (doc[change.key] != change.value) change.key: change.value,
        if (number != null && doc[TagField.track] != number)
          TagField.track: number,
      };
      final replace = _coverChanged && doc.artworkKey != _coverKey;
      if (updates.isEmpty && !replace) continue;
      next[index] = TagPatch(
        values: updates,
        artwork: replace ? _artwork : null,
        removeArtwork: replace && _artwork == null,
      );
    }
    return next;
  }

  void finish(Iterable<int> indices) {
    _finished.addAll(indices);
    _pending = null;
  }
}
