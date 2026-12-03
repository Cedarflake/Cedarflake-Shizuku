import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

final _attributes = Platform.isWindows
    ? DynamicLibrary.open('kernel32.dll').lookupFunction<
        Uint32 Function(Pointer<Utf16>),
        int Function(Pointer<Utf16>)
      >('GetFileAttributesW')
    : null;

bool isLocalReadableEntry(String path) {
  final attributes = _attributes;
  if (attributes == null) return !FileSystemEntity.isLinkSync(path);
  final nativePath = path.toNativeUtf16();
  try {
    final value = attributes(nativePath);
    if (value == 0xffffffff) {
      throw const FileSystemException('Cannot inspect file attributes');
    }
    // Reparse points and cloud placeholders must not trigger recursive traversal or hydration.
    return value & (0x400 | 0x1000 | 0x40000 | 0x400000) == 0;
  } finally {
    calloc.free(nativePath);
  }
}
