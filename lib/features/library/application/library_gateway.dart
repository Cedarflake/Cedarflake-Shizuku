import '../domain/library_snapshot.dart';

abstract interface class LibraryGateway {
  Stream<void> get changes;
  Future<LibrarySnapshot> snapshot();
  Future<ScanIssuePage> scanIssues(int sourceId, {int page = 0});
  Future<int> retryScanIssues(SourceSummary source, {String? path});
  Future<int?> reviewIssues();
  Future<void> retryTrack(int id);
  Future<void> importFolder(String path);
  Future<void> removeSource(int sourceId);
  Future<void> stop();
  Future<void> close();
}

abstract interface class SynchronizedLibraryGateway implements LibraryGateway {
  Future<void> startSynchronization();
  Future<void> relocateSource(int sourceId, String path);
  Future<void> cleanMissing(int sourceId, {int? expectedCount});
  Future<int> cleanUnplayable(
    SourceSummary source, {
    required int expectedCount,
  });
}

enum LibraryFailure implements Exception {
  storage,
  inUse,
  schema,
  overlap,
  sourceLimit,
  unavailable,
  mismatch,
  changed,
  stopped,
  busy,
  inspection,
  operation,
  selection;

  static LibraryFailure from(Object error) =>
      error is LibraryFailure ? error : LibraryFailure.storage;
}
