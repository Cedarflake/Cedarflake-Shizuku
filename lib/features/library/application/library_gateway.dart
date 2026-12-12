import '../domain/library_snapshot.dart';

abstract interface class LibraryGateway {
  Stream<void> get changes;
  Future<LibrarySnapshot> snapshot({int trackLimit = 100});
  Future<List<ScanIssue>> scanIssues(int sourceId);
  Future<List<TrackSummary>> playbackTracks();
  Future<void> importFolder(String path);
  Future<void> removeSource(int sourceId);
  Future<void> stop();
  Future<void> close();
}

class LibraryFailure implements Exception {
  const LibraryFailure(this.code);
  final String code;
  @override
  String toString() => code;
}
