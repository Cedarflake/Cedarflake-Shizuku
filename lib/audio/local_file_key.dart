import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

import 'posix_file.dart';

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

/// Filesystem identity, independent of a name or folder change.
String? localFileKey(String path) {
  if (!Platform.isWindows) return posixFileInfo(path)?.key;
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
