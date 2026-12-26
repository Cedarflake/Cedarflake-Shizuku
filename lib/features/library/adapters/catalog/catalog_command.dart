import 'dart:isolate' show SendPort;
import 'dart:typed_data';

import '../../../playback/domain/listening_progress.dart';
import '../../../playback/domain/playback_checkpoint.dart';
import '../../../tags/application/tag_editor.dart';
import '../../../tags/domain/tag_update.dart';
import '../../domain/library_snapshot.dart';
import '../../domain/personal_library.dart';
import 'catalog_reader.dart';

typedef CatalogRequest = ({int id, CatalogCommand<Object?> command});

enum CatalogEvent { changed }

sealed class CatalogCommand<T> {
  const CatalogCommand();
}

enum CatalogControl implements CatalogCommand<void> {
  watch,
  stop,
  stopPlaylistImport,
  stopTags,
  close,
}

final class RecordListening extends CatalogCommand<void> {
  const RecordListening(this.event);
  final ListeningEvent event;
}

final class ReadPlaylistFileKey extends CatalogCommand<String?> {
  const ReadPlaylistFileKey(this.path);
  final String path;
}

final class ReadPlaylistCover extends CatalogCommand<Uint8List?> {
  const ReadPlaylistCover(this.id, this.revision);
  final int id;
  final int revision;
}

final class ReadPlayback extends CatalogCommand<PlaybackCheckpoint?> {
  const ReadPlayback();
}

final class SavePlayback extends CatalogCommand<void> {
  const SavePlayback(this.cursor, this.order);
  final PlaybackCursor cursor;
  final PlaybackOrder? order;
}

final class ReadCatalog extends CatalogCommand<CatalogUpdate> {
  const ReadCatalog();
}

final class ReadIssues extends CatalogCommand<ScanIssuePage> {
  const ReadIssues(this.source, this.page);
  final int source;
  final int page;
}

/// A foreground write must preempt and requeue background synchronization.
sealed class CatalogMutation<T> extends CatalogCommand<T> {
  const CatalogMutation();
}

final class WriteTags extends CatalogMutation<TagResult> {
  const WriteTags(this.editor, this.edits, this.progress);
  final TagEditor editor;
  final List<TagUpdate> edits;
  final SendPort progress;
}

final class ChangeCollection extends CatalogMutation<int> {
  const ChangeCollection(this.change);
  final CollectionChange change;
}

final class ImportPlaylist extends CatalogMutation<PlaylistImport> {
  const ImportPlaylist(this.path);
  final String path;
}

final class ScanFolder extends CatalogMutation<void> {
  const ScanFolder(this.path, {this.replacing});
  final String path;
  final int? replacing;
}

final class RemoveSource extends CatalogMutation<void> {
  const RemoveSource(this.id);
  final int id;
}

final class CleanMissing extends CatalogMutation<void> {
  const CleanMissing(this.id, this.expectedCount);
  final int id;
  final int? expectedCount;
}

final class CleanUnplayable extends CatalogMutation<int> {
  const CleanUnplayable(this.source, this.expectedCount);
  final SourceSummary source;
  final int expectedCount;
}

final class RetryIssues extends CatalogMutation<int> {
  const RetryIssues(this.source, this.path);
  final SourceSummary source;
  final String? path;
}

final class ReviewTracks extends CatalogMutation<int?> {
  const ReviewTracks({this.trackId});
  final int? trackId;
}
