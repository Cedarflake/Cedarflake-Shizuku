import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as p;

import '../../../audio/local_file_access.dart';
import '../../../audio/local_file_key.dart';
import '../../../audio/posix_file.dart';
import '../domain/song_tags.dart';

part 'posix_tag_file.dart';

final _kernel = DynamicLibrary.open('kernel32.dll');
final _open = _kernel
    .lookupFunction<
      IntPtr Function(
        Pointer<Utf16>,
        Uint32,
        Uint32,
        IntPtr,
        Uint32,
        Uint32,
        IntPtr,
      ),
      int Function(Pointer<Utf16>, int, int, int, int, int, int)
    >('CreateFileW');
final _info = _kernel
    .lookupFunction<
      Int32 Function(IntPtr, Int32, Pointer<Uint8>, Uint32),
      int Function(int, int, Pointer<Uint8>, int)
    >('GetFileInformationByHandleEx');
final _close = _kernel
    .lookupFunction<Int32 Function(IntPtr), int Function(int)>('CloseHandle');
final _attributes = _kernel
    .lookupFunction<
      Uint32 Function(Pointer<Utf16>),
      int Function(Pointer<Utf16>)
    >('GetFileAttributesW');
final _replace = _kernel
    .lookupFunction<
      Int32 Function(
        Pointer<Utf16>,
        Pointer<Utf16>,
        Pointer<Utf16>,
        Uint32,
        IntPtr,
        IntPtr,
      ),
      int Function(
        Pointer<Utf16>,
        Pointer<Utf16>,
        Pointer<Utf16>,
        int,
        int,
        int,
      )
    >('ReplaceFileW');
final _move = _kernel
    .lookupFunction<
      Int32 Function(Pointer<Utf16>, Pointer<Utf16>),
      int Function(Pointer<Utf16>, Pointer<Utf16>)
    >('MoveFileW');

const maxEditableFileBytes = 2 * 1024 * 1024 * 1024;

typedef TagFileStamp = ({
  String key,
  int size,
  int modifiedMs,
  int changeTicks,
  int? descriptor,
});

/// Hold the writer lease across verification and commit. On POSIX this is
/// advisory, so also check the open inode and change time before exchange.
T withTagFile<T>(
  String path, {
  required bool writing,
  required T Function(TagFileStamp stamp) run,
}) => _withFile(path, writing: writing, inspectOnly: false, run: run);

T _withFile<T>(
  String path, {
  required bool writing,
  required bool inspectOnly,
  required T Function(TagFileStamp stamp) run,
}) {
  if (!Platform.isWindows) return _withPosixFile(path, run);
  if (!RegExp(r'^[a-zA-Z]:[\\/]').hasMatch(path) ||
      path.substring(2).contains(':') ||
      path.contains('\u0000') ||
      !isLocalReadablePath(path)) {
    throw TagFailure.unavailable;
  }
  return using((arena) {
    const readAttributes = 0x80;
    const writeData = 2;
    const shareRead = 1;
    const shareDelete = 4;
    const openExisting = 3;
    const noRecall = 0x100000;
    const openReparsePoint = 0x200000;
    final name = path.toNativeUtf16(allocator: arena);
    final attrs = _attributes(name);
    if (attrs == 0xffffffff) throw TagFailure.unavailable;
    if (attrs & 1 != 0) throw TagFailure.readOnly;
    final handle = _open(
      name,
      inspectOnly ? readAttributes : readAttributes | writeData,
      inspectOnly ? 7 : shareRead | (writing ? shareDelete : 0),
      0,
      openExisting,
      noRecall | openReparsePoint,
      0,
    );
    // No stale GetLastError from another FFI call. The explicit read-only
    // attribute is checked above; a failed writer lease is not safe to use.
    if (handle == -1) throw TagFailure.busy;
    try {
      final buffer = arena<Uint8>(40);
      final data = ByteData.sublistView(buffer.asTypedList(40));
      void query(int kind, int size) {
        if (_info(handle, kind, buffer, size) == 0) {
          throw TagFailure.unsupported;
        }
      }

      query(0, 40); // FileBasicInfo
      final attributes = data.getUint32(32, Endian.little);
      if (attributes & 1 != 0) throw TagFailure.readOnly;
      if (attributes & (0x400 | 0x1000 | 0x40000 | 0x400000) != 0) {
        throw TagFailure.unavailable;
      }
      final writeTime = data.getInt64(16, Endian.little);
      final changeTime = data.getInt64(24, Endian.little);
      query(1, 24); // FileStandardInfo
      if (data.getUint32(16, Endian.little) != 1) {
        // Atomic replacement would silently split hard links.
        throw TagFailure.unsupported;
      }
      final size = data.getInt64(8, Endian.little);
      if (size > maxEditableFileBytes) throw TagFailure.tooLarge;
      query(18, 24); // FileIdInfo, same representation as the catalog.
      final key = base64Url.encode(buffer.asTypedList(24));
      if (localFileKey(path) != key) throw TagFailure.changed;
      return run((
        key: key,
        size: size,
        modifiedMs: (writeTime - 116444736000000000) ~/ 10000,
        changeTicks: changeTime,
        descriptor: null,
      ));
    } finally {
      _close(handle);
    }
  });
}

/// Stage on the same volume and keep a recovery name until Windows has
/// preserved the original ACL and streams and installed the verified file.
TagFileStamp replaceTagFile(
  String path,
  TagFileStamp original,
  void Function(File staged) prepare,
) {
  final originalKey = original.key;
  final folder = File(path).parent.createTempSync('.shizuku-');
  final staged = File(p.join(folder.path, 'replacement.tmp'));
  final previous = File(p.join(folder.path, 'original.bak'));
  String? stagedKey;
  try {
    staged.createSync(exclusive: true);
    stagedKey = localFileKey(staged.path);
    if (stagedKey == null) throw TagFailure.unsupported;
    if (!Platform.isWindows) {
      return _replacePosixFile(path, original, staged, stagedKey, prepare);
    }
    return using((arena) {
      final target = path.toNativeUtf16(allocator: arena);
      final update = staged.path.toNativeUtf16(allocator: arena);
      final backup = previous.path.toNativeUtf16(allocator: arena);
      // A second handle denies renames while the source is being read.
      // The outer writer lease remains open through ReplaceFile.
      const readData = 1;
      const shareReadWrite = 3;
      const openExisting = 3;
      const noRecallAndOpenReparsePoint = 0x300000;
      final pin = _open(
        target,
        readData,
        shareReadWrite,
        0,
        openExisting,
        noRecallAndOpenReparsePoint,
        0,
      );
      if (pin == -1) throw TagFailure.busy;
      try {
        if (!isLocalReadablePath(path) || localFileKey(path) != originalKey) {
          throw TagFailure.changed;
        }
        prepare(staged);
      } finally {
        _close(pin);
      }
      if (!isLocalReadablePath(path) ||
          !isLocalReadablePath(staged.path) ||
          localFileKey(staged.path) != stagedKey ||
          localFileKey(path) != originalKey) {
        throw TagFailure.changed;
      }
      if (_replace(target, update, backup, 0, 0, 0) == 0) {
        // ERROR_UNABLE_TO_MOVE_REPLACEMENT_2 can leave the old file at
        // the backup name. MoveFile never overwrites an intervening file.
        if (localFileKey(previous.path) == originalKey) {
          _move(backup, target);
        }
        throw TagFailure.write;
      }
      // A new draft needs the installed file's actual change time and key.
      // Reads must not turn a successful commit into a spurious writer conflict.
      final current = _withFile(
        path,
        writing: false,
        inspectOnly: true,
        run: (stamp) => stamp,
      );
      if (current.key != stagedKey) throw TagFailure.changed;
      if (localFileKey(previous.path) != originalKey) {
        // A concurrent rename won the race just before ReplaceFile.
        _replace(target, backup, update, 0, 0, 0);
        throw TagFailure.changed;
      }
      _removeOwnedFile(previous, originalKey);
      return current;
    });
  } finally {
    if (stagedKey != null) _removeOwnedFile(staged, stagedKey);
    // Never recursively remove recovery data after an interrupted replacement.
    try {
      if (isLocalReadablePath(folder.path)) folder.deleteSync();
    } on FileSystemException {
      // A non-empty directory may contain the only surviving original.
    }
  }
}

void _removeOwnedFile(File file, String key) {
  try {
    if (localFileKey(file.path) == key && isLocalReadablePath(file.path)) {
      file.deleteSync();
    }
  } on FileSystemException {
    // A locked backup must remain recoverable.
  }
}
