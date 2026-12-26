import 'dart:ffi';

import 'package:ffi/ffi.dart';

// nativeapi 0.6.3 writes a complete REG_SZ but reads only 4096 bytes.
// Match its ANSI conversion for existing values, including the trailing NUL.
final _read = DynamicLibrary.open('advapi32.dll')
    .lookupFunction<
      Int32 Function(
        IntPtr,
        Pointer<Utf8>,
        Pointer<Utf8>,
        Uint32,
        Pointer<Uint32>,
        Pointer<Void>,
        Pointer<Uint32>,
      ),
      int Function(
        int,
        Pointer<Utf8>,
        Pointer<Utf8>,
        int,
        Pointer<Uint32>,
        Pointer<Void>,
        Pointer<Uint32>,
      )
    >('RegGetValueA');

const _currentUser = -2147483647; // HKEY_CURRENT_USER
const _string = 0x00000002; // RRF_RT_REG_SZ
const maxWindowsAudioBytes = 1024 * 1024;

String? readWindowsAudioValue(String scope, String key) => using((arena) {
  final path = 'Software\\NativeAPI\\Preferences\\$scope'.toNativeUtf8(
    allocator: arena,
  );
  final name = key.toNativeUtf8(allocator: arena);
  final size = arena<Uint32>();
  int read(Pointer<Void> target) =>
      _read(_currentUser, path, name, _string, nullptr, target, size);
  final status = read(nullptr);
  if (status == 2 || status == 3) return null;
  if (status != 0) throw StateError('Audio preferences unavailable ($status)');
  // The value can grow between the length query and the read.
  for (var attempt = 0; attempt < 2; attempt++) {
    final length = size.value;
    if (length == 0 || length > maxWindowsAudioBytes) break;
    final bytes = arena<Uint8>(length);
    final result = read(bytes.cast());
    if (result == 234) continue; // ERROR_MORE_DATA
    if (result != 0 ||
        size.value == 0 ||
        size.value > length ||
        bytes[size.value - 1] != 0) {
      break;
    }
    return bytes.cast<Utf8>().toDartString(length: size.value - 1);
  }
  throw StateError('Cannot read the complete audio preferences');
});

// Keep the Windows code page from altering Unicode names in new JSON values.
String windowsAudioJson(String json) => json.replaceAllMapped(
  RegExp(r'[^\x00-\x7f]'),
  (match) => '\\u${match[0]!.codeUnitAt(0).toRadixString(16).padLeft(4, '0')}',
);
