part of 'sqlite_library_gateway.dart';

class _TrackInspector {
  _TrackInspector(
    this.db,
    this.artworkCache,
    this.key,
    this.issue,
    this.stopping,
  );
  final Database db;
  final LibraryArtworkCache artworkCache;
  final String Function(String) key;
  final void Function(int, String, String) issue;
  final bool Function() stopping;
  final _probe = LibraryProbe();
  final _measurement = LibraryProbe.measureDuration();

  void close() {
    _probe.close();
    _measurement.close();
  }

  final reader = const DartAudioMetadataReader();

  Future<void Function()?> prepare(
    int source,
    String path, {
    bool force = false,
  }) async {
    final stat = await File(path).stat();
    if (stat.type != FileSystemEntityType.file) {
      throw const LibraryFailure('unavailable');
    }
    final previous = db.select(
      'SELECT id,size,modified,artwork,artwork_revision,duration_measured FROM tracks WHERE path_key=?',
      [key(path)],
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
        previous.first['size'] != stat.size ||
        previous.first['modified'] != stat.modified.millisecondsSinceEpoch ||
        db.select(
          'SELECT 1 FROM issues WHERE source_id=? AND path_key=? LIMIT 1',
          [source, key(path)],
        ).isNotEmpty) {
      final wave = extension == '.wav' ? imaWaveDurationMs(path) : null;
      final check = wave == null
          ? _probe.inspect(path)
          : (playable: true, durationMs: wave);
      if (check == null) throw const LibraryFailure('inspection');
      InspectedAudio? metadata;
      if (check.playable) {
        try {
          metadata = reader.read(path);
        } on AudioInspectionException catch (error) {
          if (error.reason == AudioInspectionFailure.unavailable) rethrow;
          metadata = recoverId3v1(File(path));
        }
      }
      final audio =
          metadata ??
          InspectedAudio(
            title: p.basename(path),
            warnings: const [AudioInspectionWarning.unsupportedMetadata],
          );
      var duration = wave ?? audio.durationMs ?? check.durationMs;
      var measuredDuration = false;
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
      final after = await File(path).stat();
      if (after.size != stat.size || after.modified != stat.modified) {
        throw const LibraryFailure('changed');
      }
      if (!check.playable) {
        return () {
          issue(source, path, 'unplayable');
          // Row retries and startup review can also confirm a decode error.
          db.execute(
            'UPDATE issues SET size=?,modified=? WHERE source_id=? AND path_key=?',
            [
              stat.size,
              stat.modified.millisecondsSinceEpoch,
              source,
              key(path),
            ],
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
      var artworkFailed = false;
      if (audio.artworkData case final bytes?) {
        if (stopping()) return null;
        final preview = createLibraryArtworkPreview(
          bytes,
          audio.artworkMimeType,
        );
        await Future<void>.delayed(Duration.zero);
        if (stopping()) return null;
        if (preview == null) {
          artworkFailed = true;
        } else {
          final stored = await artworkCache.store(
            '$trackId-${stat.modified.millisecondsSinceEpoch}-${stat.size}.cover',
            preview,
            stopping,
          );
          if (stopping()) return null;
          art = stored.path;
          artworkFailed = stored.failed;
        }
      }
      final fileKey = libraryFileKey(path);
      return () {
        db.execute('DELETE FROM issues WHERE source_id=? AND path_key=?', [
          source,
          key(path),
        ]);
        db.execute(
          '''INSERT INTO tracks(id,source_id,path,path_key,title,artist,album,genre,duration_ms,duration_measured,size,modified,artwork,artwork_revision,
                album_artist,disc_number,track_number,file_key) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
                ON CONFLICT(path_key) DO UPDATE SET title=excluded.title,artist=excluded.artist,album=excluded.album,genre=excluded.genre,duration_ms=excluded.duration_ms,duration_measured=excluded.duration_measured,size=excluded.size,modified=excluded.modified,artwork=excluded.artwork,artwork_revision=excluded.artwork_revision,
                album_artist=excluded.album_artist,disc_number=excluded.disc_number,track_number=excluded.track_number,file_key=excluded.file_key,missing=0''',
          [
            trackId,
            source,
            path,
            key(path),
            audio.title,
            audio.artist,
            audio.album,
            audio.genre,
            duration,
            measuredDuration ? 1 : 0,
            stat.size,
            stat.modified.millisecondsSinceEpoch,
            art,
            artworkFailed || audio.warnings.isNotEmpty
                ? 0
                : libraryArtworkRevision,
            audio.albumArtist,
            audio.discNumber,
            audio.trackNumber,
            fileKey,
          ],
        );
        if (audio.warnings.isNotEmpty || artworkFailed) {
          issue(source, path, 'metadata');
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
