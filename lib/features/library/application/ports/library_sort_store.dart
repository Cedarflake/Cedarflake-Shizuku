import '../../domain/library_browse.dart';

abstract interface class LibrarySortStore {
  LibrarySort? load(LibrarySection section);
  bool save(LibrarySection section, LibrarySort sort);
}
