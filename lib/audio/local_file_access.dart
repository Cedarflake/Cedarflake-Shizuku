import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

import 'posix_file.dart';

final _attributes = Platform.isWindows
    ? DynamicLibrary.open('kernel32.dll').lookupFunction<
        Uint32 Function(Pointer<Utf16>),
        int Function(Pointer<Utf16>)
      >('GetFileAttributesW')
    : null;

int? _windowsAttributes(String path) {
  final nativePath = path.toNativeUtf16();
  try {
    final value = _attributes!(nativePath);
    return value == 0xffffffff ? null : value;
  } finally {
    calloc.free(nativePath);
  }
}

/// A link, inaccessible entry or unknown error is never proof of a move.
bool isLocalPathAbsent(String path) {
  if (!Platform.isWindows) return posixPathAbsent(path);
  if (_windowsAttributes(path) != null) return false;
  try {
    // A separate GetLastError FFI call can lose the thread's error code.
    // dart:io returns the metadata error together with the failed operation.
    File(path).lastModifiedSync();
    return false;
  } on FileSystemException catch (error) {
    final code = error.osError?.errorCode;
    return code == 2 || code == 3;
  }
}

bool isLocalReadableEntry(String path) {
  if (!Platform.isWindows) return !FileSystemEntity.isLinkSync(path);
  final value = _windowsAttributes(path);
  if (value == null) {
    throw const FileSystemException('Cannot inspect file attributes');
  }
  // Reject reparse points and offline/recall placeholders before opening.
  return value & (0x400 | 0x1000 | 0x40000 | 0x400000) == 0;
}

bool isLocalReadablePath(String file) {
  final path = File(file);
  if (!isLocalReadableEntry(file)) return false;
  var parent = path.parent;
  while (true) {
    if (!isLocalReadableEntry(parent.path)) return false;
    final next = parent.parent;
    if (next.path == parent.path) return true;
    parent = next;
  }
}
