import '../../../../audio/local_file_key.dart';
import '../../../tags/application/tag_editor.dart';
import '../../../tags/domain/song_tags.dart';
import '../../../tags/domain/tag_update.dart';
import 'catalog_job.dart';
import 'library_schema.dart';

extension TagJob on CatalogJob {
  Future<TagResult> writeTags(
    TagEditor editor,
    List<TagUpdate> edits,
    void Function(int) progress,
    Map<int, EditedFile> changed,
  ) async {
    final failures = <int, TagFailure>{};
    final stale = <int>{};
    final clock = Stopwatch()..start();
    if (edits.length != edits.map((e) => e.id).toSet().length ||
        edits.any((e) => e.patch.isEmpty)) {
      throw TagFailure.invalid;
    }
    await cache.initialize(stopped);
    for (final (i, edit) in edits.indexed) {
      if (stopped()) break;
      if (i == 0 || i == edits.length - 1 || clock.elapsedMilliseconds >= 80) {
        progress(i + 1);
        clock.reset();
      }
      final doc = edit.original;
      final int? source;
      final TagDocument installed;
      try {
        source = _source(edit);
        installed = await editor.save(doc, edit.patch);
      } on TagFailure catch (error) {
        failures[edit.id] = error;
        continue;
      } catch (_) {
        failures[edit.id] = TagFailure.write;
        continue;
      }
      changed[edit.id] = (
        token: edit.token,
        before: doc.fileKey,
        after: installed.fileKey,
      );
      try {
        final commit = await inspector.prepare(
          source,
          doc.path,
          force: true,
          committed: true,
        );
        if (commit == null || localFileKey(doc.path) != installed.fileKey) {
          throw TagFailure.changed;
        }
        final db = catalog.db;
        catalogTransaction(db, () {
          commit();
          if (db.select('SELECT file_key FROM tracks WHERE id=?', [
                edit.id,
              ]).single['file_key'] !=
              installed.fileKey) {
            throw TagFailure.changed;
          }
          db.execute(
            '''UPDATE playback_cursor SET active_file_key=?
             WHERE active_path=? AND active_file_key=? AND EXISTS(
             SELECT 1 FROM playback_entries WHERE entry_id=playback_cursor.active_id AND song_token=?)''',
            [installed.fileKey, doc.path, doc.fileKey, edit.token],
          );
        });
      } catch (_) {
        stale.add(edit.id);
      }
    }
    if (changed.isNotEmpty) publish(tracksChanged: true);
    return TagResult(edited: changed, failures: failures, needsRefresh: stale);
  }

  int? _source(TagUpdate edit) {
    final rows = catalog.db.select(
      '''
      SELECT t.source_id,t.path,t.file_key,t.size,t.modified,t.missing,t.detached_unplayable,s.state
      FROM tracks t JOIN song_identity i ON i.track_id=t.id
      LEFT JOIN sources s ON t.source_id=s.id
      WHERE t.id=? AND i.token=?
    ''',
      [edit.id, edit.token],
    );
    if (rows.isEmpty) throw TagFailure.changed;
    final row = rows.single;
    final doc = edit.original;
    if (row['missing'] == 1 ||
        row['detached_unplayable'] == 1 ||
        row['state'] == 'unavailable') {
      throw TagFailure.unavailable;
    }
    if (row['path'] != doc.path ||
        row['file_key'] != doc.fileKey ||
        row['size'] != doc.size ||
        row['modified'] != doc.modifiedMs) {
      throw TagFailure.changed;
    }
    return row['source_id'] as int?;
  }
}
