import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../../../../audio/local_file_access.dart';
import '../../application/library_failure.dart';
import 'library_schema.dart';
import 'source_catalog.dart';

/// Verify the confirmation set against disk before retiring catalog rows.
extension CatalogCleanup on SourceCatalog {
  Future<int> cleanUnplayable(
    int id,
    String root,
    int expectedCount,
    bool Function() stopped,
  ) async {
    final source = db.select('SELECT path,state FROM sources WHERE id=?', [
      id,
    ]).firstOrNull;
    if (source == null || source['path'] != root) {
      throw LibraryFailure.changed;
    }
    if (source['state'] == 'unavailable' || !available(id, root)) {
      throw LibraryFailure.unavailable;
    }
    // Keep the confirmation set in temporary storage. No catalog transaction
    // spans file checks, and closing the worker cannot publish a partial pass.
    db.execute(
      '''
      CREATE TEMP TABLE cleanup AS
      SELECT path_key,path,size,modified FROM issues i
      WHERE source_id=? AND $unplayableCandidate
    ''',
      [id],
    );
    try {
      await _verify(id, root, expectedCount, stopped, (path, row) {
        if (!isLocalReadablePath(path)) return false;
        final stat = FileStat.statSync(path);
        return stat.type == FileSystemEntityType.file &&
            stat.size == row['size'] &&
            stat.modified.millisecondsSinceEpoch == row['modified'];
      });
      var count = 0;
      catalogTransaction(db, () {
        const selected =
            'source_id=? AND path_key IN (SELECT path_key FROM cleanup)';
        detachRetained(
          id,
          'missing=0 AND path_key IN (SELECT path_key FROM cleanup)',
        );
        db.execute('DELETE FROM tracks WHERE missing=0 AND $selected', [id]);
        db.execute('DELETE FROM issue_review WHERE $selected', [id]);
        db.execute("UPDATE issues SET code='dismissed' WHERE $selected", [id]);
        count = db.updatedRows;
      });
      return count;
    } finally {
      db.execute('DROP TABLE temp.cleanup');
    }
  }

  Future<void> cleanMissing(
    int id,
    int? expectedCount,
    bool Function() stopped,
  ) async {
    final rows = db.select('SELECT path FROM sources WHERE id=?', [id]);
    if (rows.isEmpty) throw LibraryFailure.unavailable;
    final root = rows.single['path'] as String;
    if (!available(id, root)) throw LibraryFailure.unavailable;
    db.execute(
      'CREATE TEMP TABLE cleanup AS SELECT id,path FROM tracks WHERE source_id=? AND missing=1',
      [id],
    );
    try {
      await _verify(
        id,
        root,
        expectedCount,
        stopped,
        (path, _) => isLocalPathAbsent(path),
      );
      catalogTransaction(db, () {
        const selected =
            'source_id=? AND missing=1 AND id IN (SELECT id FROM cleanup)';
        db.execute(
          'DELETE FROM issues WHERE source_id=? AND path_key IN (SELECT path_key FROM tracks WHERE $selected)',
          [id, id],
        );
        detachRetained(id, 'missing=1 AND id IN (SELECT id FROM cleanup)');
        db.execute('DELETE FROM tracks WHERE $selected', [id]);
      });
    } finally {
      db.execute('DROP TABLE temp.cleanup');
    }
  }

  Future<void> _verify(
    int id,
    String root,
    int? expectedCount,
    bool Function() stopped,
    bool Function(String, Row) matches,
  ) async {
    if (expectedCount != null &&
        db.select('SELECT count(*) AS n FROM cleanup').single['n'] !=
            expectedCount) {
      throw LibraryFailure.changed;
    }
    var cursor = 0;
    while (!stopped()) {
      final batch = db.select(
        'SELECT rowid,* FROM cleanup WHERE rowid>? ORDER BY rowid LIMIT 64',
        [cursor],
      );
      if (batch.isEmpty) break;
      for (final row in batch) {
        cursor = row['rowid'] as int;
        final path = row['path'] as String;
        try {
          if (p.isWithin(root, path) && matches(path, row)) continue;
        } on FileSystemException {
          // Inaccessible files stay eligible for later recovery.
        }
        db.execute('DELETE FROM cleanup WHERE rowid=?', [cursor]);
      }
      await Future<void>.delayed(Duration.zero);
    }
    if (stopped()) throw LibraryFailure.stopped;
    if (!available(id, root)) throw LibraryFailure.unavailable;
  }
}
