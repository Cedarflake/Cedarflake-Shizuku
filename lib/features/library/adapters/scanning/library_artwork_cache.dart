import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../../../../audio/local_file_access.dart';

const libraryArtworkRevision = 1;

class LibraryArtworkCache {
  LibraryArtworkCache(
    this._database,
    Directory directory, {
    this.maxBytes = 256 * 1024 * 1024,
    this.maxFiles = 4096,
  }) : _directory = Directory(p.normalize(p.absolute(directory.path))) {
    if (maxBytes < 1) throw ArgumentError.value(maxBytes, 'maxBytes');
    if (maxFiles < 1) throw ArgumentError.value(maxFiles, 'maxFiles');
  }

  final Database _database;
  final Directory _directory;
  final int maxBytes;
  final int maxFiles;
  final _files = <String, int>{};
  var _bytes = 0;
  var _initialized = false;
  var _initializationFailed = false;
  int _referenceChanges = 0;

  int get referenceChanges => _referenceChanges;

  Future<bool> contains(String path) async =>
      p.equals(p.dirname(p.normalize(p.absolute(path))), _directory.path) &&
      await _isRegularFile(path);

  Future<bool> initialize(bool Function() cancelled) async {
    if (_initialized) return !cancelled();
    _initializationFailed = false;
    _files.clear();
    _bytes = 0;
    try {
      if (cancelled()) return false;
      await _requireDirectory();
      await for (final entry in _directory.list(followLinks: false)) {
        if (cancelled()) return false;
        if (entry is! File || !await _isRegularFile(entry.path)) continue;
        _remember(entry.path, await entry.length());
        if (entry.path.endsWith('.tmp') ||
            _database.select('SELECT 1 FROM tracks WHERE artwork=? LIMIT 1', [
              entry.path,
            ]).isEmpty) {
          await _evict(entry.path);
        }
        if (!await _makeRoom(0, 0, cancelled)) return false;
      }
      if (cancelled()) return false;
      _initialized = true;
      return true;
    } on FileSystemException {
      _initializationFailed = true;
      return false;
    }
  }

  Future<({String? path, bool failed})> store(
    String name,
    Uint8List bytes,
    bool Function() cancelled,
  ) async {
    if (cancelled()) return (path: null, failed: false);
    if (name.isEmpty ||
        name != p.basename(name) ||
        name.contains(RegExp(r'[\\/:]')) ||
        !name.endsWith('.cover') ||
        bytes.isEmpty ||
        bytes.length > maxBytes ||
        bytes.length > 8 * 1024 * 1024) {
      return (path: null, failed: true);
    }
    if (_initializationFailed || !await initialize(cancelled)) {
      return (path: null, failed: !cancelled());
    }
    final destination = p.join(_directory.path, name);
    final temporary = File('$destination.tmp');
    var ownsTemporary = false;
    try {
      await _requireDirectory();
      if (!await _admitDestination(destination)) {
        return (path: null, failed: true);
      }
      if (_files.containsKey(temporary.path)) {
        await _evict(temporary.path);
      }
      if (await FileSystemEntity.type(temporary.path, followLinks: false) !=
          FileSystemEntityType.notFound) {
        return (path: null, failed: true);
      }
      if (!await _makeRoom(bytes.length, 1, cancelled)) {
        return (path: null, failed: false);
      }
      await temporary.create(exclusive: true);
      ownsTemporary = true;
      _remember(temporary.path, bytes.length);
      if (cancelled()) return (path: null, failed: false);
      if (!await _isRegularFile(temporary.path)) {
        return (path: null, failed: true);
      }
      await temporary.writeAsBytes(bytes, flush: true);
      if (cancelled()) return (path: null, failed: false);
      await _requireDirectory();
      if (!await _isRegularFile(temporary.path) ||
          !await _admitDestination(destination)) {
        return (path: null, failed: true);
      }
      await temporary.rename(destination);
      ownsTemporary = false;
      _forget(temporary.path);
      _remember(destination, bytes.length);
      if (cancelled()) {
        await _evict(destination);
        return (path: null, failed: false);
      }
      return (path: destination, failed: false);
    } on FileSystemException {
      return (path: null, failed: true);
    } finally {
      if (ownsTemporary) await _discardTemporary(temporary);
    }
  }

  Future<void> _requireDirectory() async {
    if (await FileSystemEntity.type(_directory.path, followLinks: false) !=
            FileSystemEntityType.directory ||
        !isLocalReadableEntry(_directory.path)) {
      throw FileSystemException(
        'Artwork directory is unavailable',
        _directory.path,
      );
    }
  }

  Future<bool> _isRegularFile(String path) async =>
      await FileSystemEntity.type(path, followLinks: false) ==
          FileSystemEntityType.file &&
      isLocalReadableEntry(path);

  Future<bool> _admitDestination(String path) async {
    final type = await FileSystemEntity.type(path, followLinks: false);
    if (type == FileSystemEntityType.notFound) {
      _forget(path);
      return true;
    }
    if (type != FileSystemEntityType.file || !isLocalReadableEntry(path)) {
      return false;
    }
    _remember(path, await File(path).length());
    return true;
  }

  Future<bool> _makeRoom(
    int incomingBytes,
    int incomingFiles,
    bool Function() cancelled,
  ) async {
    while (_bytes + incomingBytes > maxBytes ||
        _files.length + incomingFiles > maxFiles) {
      if (cancelled()) return false;
      await _evict(_files.keys.first);
    }
    return !cancelled();
  }

  Future<void> _evict(String path) async {
    await _requireDirectory();
    final removable = await _isRegularFile(path);
    _database.execute(
      'UPDATE tracks SET artwork=NULL,artwork_revision=0 WHERE artwork=?',
      [path],
    );
    if (_database.updatedRows > 0) _referenceChanges++;
    if (removable) await File(path).delete();
    _forget(path);
  }

  Future<void> _discardTemporary(File temporary) async {
    try {
      await _requireDirectory();
      if (await _isRegularFile(temporary.path)) await temporary.delete();
      _forget(temporary.path);
    } on FileSystemException {
      // Retain the reservation until this file can be removed or inspected again.
    }
  }

  void _remember(String path, int bytes) {
    _bytes += bytes - (_files[path] ?? 0);
    _files[path] = bytes;
  }

  void _forget(String path) {
    _bytes -= _files.remove(path) ?? 0;
  }
}
