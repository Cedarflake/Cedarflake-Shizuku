import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

import '../../../../audio/local_file_access.dart';
import '../../../../audio/local_file_key.dart';
import '../../../../audio/posix_file.dart';
import '../../application/library_failure.dart';

/// A worker-side snapshot. The public file key stays compatible with queue
/// entries and tag drafts, but an inode alone does not establish a move.
final class CatalogFile {
  const CatalogFile._(
    this.size,
    this.modified,
    this.key, {
    this.birthNs,
    this.modifiedNs,
    this.links = 1,
  });

  final int size;
  final int modified;
  final String? key;
  final int? birthNs;
  final int? modifiedNs;
  final int links;

  static CatalogFile read(String path) {
    if (!Platform.isWindows) {
      final info = posixFileInfo(path);
      if (info != null) {
        if (info.mode & 0xf000 != 0x8000) throw LibraryFailure.unavailable;
        return CatalogFile._(
          info.size,
          info.modifiedMs,
          info.key,
          birthNs: info.birthNs,
          modifiedNs: info.modifiedNs,
          links: info.links,
        );
      }
      // Some mounts do not supply usable inode numbers.
      if (!isLocalReadablePath(path)) throw LibraryFailure.unavailable;
    }
    final stat = FileStat.statSync(path);
    if (stat.type != FileSystemEntityType.file) {
      throw LibraryFailure.unavailable;
    }
    return CatalogFile._(
      stat.size,
      stat.modified.millisecondsSinceEpoch,
      Platform.isWindows ? localFileKey(path) : null,
    );
  }

  bool matches(Row row) =>
      size == row['size'] &&
      modified == row['modified'] &&
      key == row['file_key'] &&
      birthNs == row['birth_ns'] &&
      modifiedNs == row['modified_ns'];

  bool confirmsMove(Row old) {
    if (key == null || links != 1 || !matches(old)) return false;
    // Without a birth time, require a matching sub-millisecond timestamp.
    // Coarse clocks and legacy rows cannot disambiguate a recycled inode.
    final precise = modifiedNs;
    return Platform.isWindows ||
        birthNs != null ||
        (precise != null && precise % 1000000 != 0);
  }

  bool unchangedAt(String path) {
    try {
      final current = read(path);
      return current.size == size &&
          current.modified == modified &&
          current.key == key &&
          current.birthNs == birthNs &&
          current.modifiedNs == modifiedNs &&
          current.links == links;
    } on LibraryFailure {
      return false;
    }
  }
}

// ENOENT below a broken directory link cannot establish that its former
// children disappeared. Check the first existing ancestor as well.
bool confirmedAbsent(String path) {
  if (!isLocalPathAbsent(path)) return false;
  var parent = File(path).parent;
  while (isLocalPathAbsent(parent.path)) {
    if (parent.path == parent.parent.path) return false;
    parent = parent.parent;
  }
  try {
    return isLocalReadablePath(parent.path);
  } on FileSystemException {
    return false;
  }
}
