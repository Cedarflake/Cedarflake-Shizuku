import 'dart:async';
import 'dart:typed_data';

import 'package:cedarflake_shizuku/audio/song_identity.dart';
import 'package:cedarflake_shizuku/features/library/domain/library_snapshot.dart';
import 'package:cedarflake_shizuku/features/tags/application/tag_edit_controller.dart';
import 'package:cedarflake_shizuku/features/tags/application/tag_store.dart';
import 'package:cedarflake_shizuku/features/tags/domain/song_tags.dart';
import 'package:cedarflake_shizuku/features/tags/domain/tag_update.dart';
import 'package:flutter_test/flutter_test.dart';

class _Store implements TagStore {
  bool failSecond = false;
  bool changed = false;
  final calls = <List<TagUpdate>>[];
  final started = Completer<void>();
  Completer<void>? gate;
  @override
  Future<TagDocument> readTags(
    String path, {
    required bool includeArtwork,
  }) async {
    final (name, number) = switch (path) {
      '2.flac' => ('Alpha', '5'),
      '1.flac' => ('Bravo', '9'),
      _ => ('Alpha', '7'),
    };
    return TagDocument(
      path: path,
      fileKey: changed ? 'external' : path,
      size: 10,
      modifiedMs: 1,
      revision: path,
      values: {
        TagField.title: path,
        TagField.album: name,
        TagField.year: '2025',
        TagField.artist: 'artist',
        TagField.track: number,
        TagField.lyrics: 'inline',
      },
      artworkKey: 'old',
      artwork: includeArtwork ? Uint8List(8) : null,
    );
  }

  @override
  Future<TagResult> writeTags(
    List<TagUpdate> edits, {
    required void Function(int) progress,
  }) async {
    calls.add(edits);
    if (!started.isCompleted) started.complete();
    final wait = gate;
    if (wait != null) await wait.future;
    final updated = <int, EditedFile>{};
    final failures = <int, TagFailure>{};
    for (final (index, song) in edits.indexed) {
      if (index == 1 && failSecond) {
        failures[song.id] = TagFailure.busy;
      } else {
        updated[song.id] = (
          token: song.token,
          before: song.original.fileKey,
          after: 'new',
        );
      }
      if (wait != null) break;
    }
    return TagResult(edited: updated, failures: failures);
  }

  @override
  Future<void> stopTagWrite() async {
    gate!.complete();
    gate = null;
  }
}

void main() {
  final tracks = [
    for (final i in [2, 1, 3])
      TrackSummary(
        id: i,
        sourceId: 1,
        title: 't$i',
        path: '$i.flac',
        identity: SongIdentity('t$i', fileKey: '$i.flac'),
      ),
  ];
  Future<TagEditController> open(_Store store, {bool single = false}) async {
    final model = TagEditController(
      store,
      single ? [tracks.first] : tracks,
      (_) async {},
    );
    addTearDown(model.dispose);
    await model.open();
    return model;
  }

  test('only explicit batch changes survive undo, mixed values and per-file differences', () async {
    final store = _Store();
    final model = await open(store);
    final draft = model.draft!;
    expect(draft.mixed(TagField.album), isTrue);
    expect(draft.text(TagField.year), '2025');
    expect(draft.originals.first!.artwork, isNull);
    expect(draft.originals.first![TagField.lyrics], isNull);
    draft.setText(TagField.title, 'unchanged');
    draft.setText(TagField.lyrics, 'no');
    draft.setText(TagField.album, 'Alpha');
    expect(draft.pending.keys, [1]);
    draft.setText(TagField.album, '');
    expect(draft.pending, isEmpty);
    draft.clear(TagField.album);
    expect(draft.pending[0]!.values, {TagField.album: null});
    draft.undo(TagField.album);
    draft.cover(null, null);
    expect(draft.pending.values.every((p) => p.removeArtwork), isTrue);
    draft.undoCover();
    draft.numbering(enabled: true, start: '999999');
    expect(model.canSave, isFalse);
    draft.numbering(start: '5');
    expect(draft.pending.keys, [1]);
    expect(await model.save(), isTrue);
    final saved = store.calls.single.single;
    expect(saved.id, 1);
    expect(saved.patch.values, {TagField.track: '6'});
  });

  test('a failed file keeps its number on retry without rewriting successful files', () async {
    final store = _Store()..failSecond = true;
    final model = await open(store);
    model.draft!.numbering(enabled: true, start: '11');
    expect(await model.save(), isFalse);
    expect(model.failure(1), TagFailure.busy);
    expect(model.saved, 2);
    expect(model.draft!.pending.keys, [1]);
    store.failSecond = false;
    expect(await model.save(), isTrue);
    expect(store.calls.last.single.id, 1);
    expect(store.calls.last.single.patch.values, {TagField.track: '12'});
    expect(model.saved, 3);
  });

  test(
    'stop finishes the in-flight file and keeps the rest for the next save',
    () async {
      final store = _Store()..gate = Completer<void>();
      final model = await open(store);
      model.draft!.setText(TagField.genre, 'Test');
      final first = model.save();
      await store.started.future;
      await model.stop();
      expect(await first, isFalse);
      expect(model.saved, 1);
      expect(model.canSave, isTrue);
      expect(await model.save(), isTrue);
      expect(store.calls.last.map((item) => item.id), [1, 3]);
    },
  );

  test(
    'single song clears embedded lyrics explicitly and blocks replaced files',
    () async {
      final store = _Store();
      final model = await open(store, single: true);
      model.draft!.setText(TagField.lyrics, '');
      expect(model.draft!.pending[0]!.values, {TagField.lyrics: null});
      model.draft!.setText(TagField.year, '20');
      expect(model.canSave, isFalse);
      model.draft!.undo(TagField.year);
      expect(model.canSave, isTrue);
      store.changed = true;
      final changed = await open(store, single: true);
      expect(changed.failure(0), TagFailure.changed);
      expect(changed.canSave, isFalse);
      expect(store.calls, isEmpty);
    },
  );
}
