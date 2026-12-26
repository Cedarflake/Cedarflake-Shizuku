import 'package:flutter/foundation.dart';

import '../domain/library_snapshot.dart';
import '../domain/personal_lists.dart';

/// Read access shared by browsing, collection commands and media exchange.
abstract interface class LibraryReadModel implements Listenable {
  LibrarySnapshot get snapshot;
  PersonalLists get lists;
  bool get loading;
  bool get blocked;
  bool get isRetiring;
  TrackSummary? trackById(int id);
  TrackSummary? trackByPath(String path);
}
