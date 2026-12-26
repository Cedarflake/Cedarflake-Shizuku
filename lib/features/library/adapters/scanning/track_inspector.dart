import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:mpv_audio_kit/library_probe.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../../../../audio/artwork_preview.dart';
import '../../../../audio/audio_metadata_reader.dart';
import '../../../../audio/ima_wave.dart';
import '../../../../audio/inspected_audio.dart';
import '../../../../audio/local_file_access.dart';
import '../../application/library_failure.dart';
import '../../domain/library_snapshot.dart';
import 'library_artwork_cache.dart';
import '../catalog/catalog_file.dart';
import '../catalog/source_catalog.dart';

class TrackInspector {
  TrackInspector(this.catalog, this.artworkCache, this.reader, this.stopping);

  final SourceCatalog catalog;
  Database get db => catalog.db;
  final LibraryArtworkCache artworkCache;
  final AudioMetadataReader reader;
  final bool Function() stopping;
  final _probe = LibraryProbe();
  final _measurement = LibraryProbe.measureDuration();

  void close() {
    _probe.close();
    _measurement.close();
  }

  Future<void Function()?> prepare(
    int? source,
    String path, {
    bool force = false,
    bool committed = false,
    bool requirePlayable = false,
    CatalogFile? snapshot,
  }) async {
    // Once a tag replacement has completed, finish indexing that file even
    // when a cancellation request arrives. Stop before the next one.
    bool interrupted() => !committed && stopping();
    final stat = snapshot ?? CatalogFile.read(path);
    final previous = db.select(
      'SELECT id,size,modified,file_key,birth_ns,modified_ns,artwork,artwork_revision,duration_measured FROM tracks WHERE path_key=?',
      [catalog.key(path)],
    );
    final previousArtwork = previous.isEmpty
        ? null
        : previous.first['artwork'] as String?;
    final needsArtwork =
        previous.isEmpty ||
        previous.first['artwork_revision'] != libraryArtworkRevision ||
        (previousArtwork != null &&
            !await artworkCache.contains(previousArtwork));
    final extension = p.extension(path).toLowerCase();
    // A null marker predates duration probing. Refresh on a manual rescan.
    if (force ||
        previous.isEmpty ||
        needsArtwork ||
        (previous.first['duration_measured'] == null &&
            (extension == '.mp3' || extension == '.wav')) ||
        !stat.matches(previous.first) ||
        db.select(
          'SELECT 1 FROM issues WHERE source_id=? AND path_key=? LIMIT 1',
          [source, catalog.key(path)],
        ).isNotEmpty) {
      final wave = extension == '.wav' ? imaWaveDurationMs(path) : null;
      final check = wave == null
          ? _probe.inspect(path)
          : (playable: true, durationMs: wave);
      if (check == null || (requirePlayable && !check.playable)) {
        throw LibraryFailure.inspection;
      }
      final metadata = check.playable ? reader.readWithRecovery(path) : null;
      final audio =
          metadata ??
          InspectedAudio(
            title: p.basename(path),
            warnings: const [AudioInspectionWarning.unsupportedMetadata],
          );
      var duration = wave ?? audio.durationMs ?? check.durationMs;
      var measuredDuration = wave != null || audio.durationFromSamples;
      if (check.playable &&
          extension == '.mp3' &&
          duration != null &&
          duration > 0 &&
          duration < 599000 &&
          ((duration - (check.durationMs ?? duration)).abs() > 2000 ||
              _hasFiller(File(path), stat.size))) {
        final measured = _measurement.inspect(path)?.durationMs;
        if (measured != null) {
          measuredDuration = true;
          if ((measured - duration).abs() > 2000) duration = measured;
        }
      }
      void verify() {
        if (!isLocalReadablePath(path) || !stat.unchangedAt(path)) {
          throw LibraryFailure.changed;
        }
      }

      // A replacement at a known path keeps its catalog ID. Its new file key
      // may still belong to an unrelated missing song in the same catalog.
      final recycled =
          previous.isEmpty || previous.first['file_key'] == stat.key
          ? null
          : catalog
                .matchFile(stat, excluding: previous.first['id'] as int)
                .reused;

      if (!check.playable) {
        verify();
        return () {
          if (source == null) {
            if (recycled != null) catalog.retireFileKey(recycled);
            db.execute(
              'UPDATE tracks SET detached_unplayable=1,missing=0,size=?,modified=?,file_key=?,birth_ns=?,modified_ns=? WHERE path_key=? AND source_id IS NULL',
              [
                stat.size,
                stat.modified,
                stat.key,
                stat.birthNs,
                stat.modifiedNs,
                catalog.key(path),
              ],
            );
            return;
          }
          catalog.issue(source, path, ScanIssueKind.unplayable, file: stat);
          db.execute(
            'UPDATE tracks SET detached_unplayable=1,missing=0 WHERE path_key=? AND source_id IS NULL',
            [catalog.key(path)],
          );
        };
      }
      final trackId = previous.isEmpty
          ? db
                .select(
                  "SELECT COALESCE((SELECT seq FROM sqlite_sequence WHERE name='tracks'),0)+1 AS id",
                )
                .first['id']
          : previous.first['id'];
      String? art;
      String? artworkKey;
      var artworkFailed = false;
      if (audio.artworkData case final bytes?) {
        if (interrupted()) return null;
        final preview = createArtworkPreview(bytes, audio.artworkMimeType);
        await Future<void>.delayed(Duration.zero);
        if (interrupted()) return null;
        if (preview == null) {
          artworkFailed = true;
        } else {
          final digest = sha256.convert(preview).toString();
          final stored = await artworkCache.store(
            '$trackId-$digest.cover',
            preview,
            interrupted,
          );
          if (interrupted()) return null;
          art = stored.path;
          if (art != null) artworkKey = digest;
          artworkFailed = stored.failed;
        }
      }
      verify();
      return () {
        if (recycled != null) catalog.retireFileKey(recycled);
        db.execute('DELETE FROM issues WHERE source_id=? AND path_key=?', [
          source,
          catalog.key(path),
        ]);
        db.execute(
          '''INSERT INTO tracks(id,source_id,path,path_key,title,artist,album,genre,duration_ms,duration_measured,size,modified,artwork,artwork_revision,
                album_artist,disc_number,track_number,file_key,artwork_key,birth_ns,modified_ns) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
                ON CONFLICT(path_key) DO UPDATE SET source_id=COALESCE(excluded.source_id,tracks.source_id),
                path=excluded.path,title=excluded.title,artist=excluded.artist,album=excluded.album,genre=excluded.genre,duration_ms=excluded.duration_ms,duration_measured=excluded.duration_measured,size=excluded.size,modified=excluded.modified,artwork=excluded.artwork,artwork_revision=excluded.artwork_revision,
                album_artist=excluded.album_artist,disc_number=excluded.disc_number,track_number=excluded.track_number,file_key=excluded.file_key,artwork_key=excluded.artwork_key,
                birth_ns=excluded.birth_ns,modified_ns=excluded.modified_ns,missing=0,detached_unplayable=0''',
          [
            trackId,
            source,
            path,
            catalog.key(path),
            audio.title,
            audio.artist,
            audio.album,
            audio.genre,
            duration,
            measuredDuration ? 1 : 0,
            stat.size,
            stat.modified,
            art,
            artworkFailed || audio.warnings.isNotEmpty
                ? 0
                : libraryArtworkRevision,
            audio.albumArtist,
            audio.discNumber,
            audio.trackNumber,
            stat.key,
            artworkKey,
            stat.birthNs,
            stat.modifiedNs,
          ],
        );
        if (source != null && (audio.warnings.isNotEmpty || artworkFailed)) {
          catalog.issue(source, path, ScanIssueKind.metadata, file: stat);
        }
      };
    }

    return null;
  }
}

// Damaged copies can retain their original length and headers while large
// regions contain only 00 or FF. This only triggers a bounded second decode.
bool _hasFiller(File file, int size) {
  const block = 4096;
  if (size < 4 * block) return false;
  final input = file.openSync();
  try {
    for (final offset in [size ~/ 10, size * 9 ~/ 10]) {
      input.setPositionSync(offset);
      final bytes = input.readSync(block);
      if (bytes.length == block &&
          (bytes.first == 0 || bytes.first == 255) &&
          bytes.every((b) => b == bytes.first)) {
        return true;
      }
    }
    return false;
  } finally {
    input.closeSync();
  }
}
