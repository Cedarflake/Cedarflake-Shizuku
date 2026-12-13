import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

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

/// Volume serial + 128-bit FileId. An unsupported filesystem cannot prove a move.
String? libraryFileKey(String path) {
  if (!Platform.isWindows) return null;
  return using((arena) {
    const readAttributes = 0x80;
    const shareReadWriteDelete = 7;
    const openExisting = 3;
    const backupSemantics = 0x02000000;
    const openReparsePoint = 0x00200000;
    const noRecall = 0x00100000;
    final handle = _open(
      path.toNativeUtf16(allocator: arena),
      readAttributes,
      shareReadWriteDelete,
      0,
      openExisting,
      backupSemantics | openReparsePoint | noRecall,
      0,
    );
    if (handle == -1) return null;
    try {
      const fileIdInfo = 18;
      const bytes = 8 + 16;
      final buffer = arena<Uint8>(bytes);
      if (_info(handle, fileIdInfo, buffer, bytes) == 0) return null;
      final data = buffer.asTypedList(bytes);
      if (data.skip(8).every((byte) => byte == 0)) return null;
      return base64Url.encode(data);
    } finally {
      _close(handle);
    }
  });
}

final _attributes = _kernel
    .lookupFunction<
      Uint32 Function(Pointer<Utf16>),
      int Function(Pointer<Utf16>)
    >('GetFileAttributesW');
final _lastError = _kernel.lookupFunction<Uint32 Function(), int Function()>(
  'GetLastError',
);

/// File.exists() alone cannot distinguish absence from denied access.
bool libraryPathAbsent(String path) {
  if (!Platform.isWindows) return false;
  final native = path.toNativeUtf16();
  try {
    final lastError = _lastError;
    if (_attributes(native) != 0xffffffff) return false;
    final code = lastError();
    return code == 2 || code == 3;
  } finally {
    calloc.free(native);
  }
}
