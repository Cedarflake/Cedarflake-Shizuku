import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as p;

/// Select a file in its parent or navigate to a directory without opening a file.
Future<bool> openInExplorer(String path, {required bool select}) async {
  if (!Platform.isWindows ||
      !p.windows.isAbsolute(path) ||
      p.windows.isRootRelative(path) ||
      path.contains('\u0000')) {
    return false;
  }
  try {
    return await Isolate.run(() => _open(p.windows.normalize(path), select));
  } catch (_) {
    return false;
  }
}

bool _open(String path, bool select) {
  final expected = select
      ? FileSystemEntityType.file
      : FileSystemEntityType.directory;
  if (FileSystemEntity.typeSync(path) != expected) return false;

  // Keep COM initialization, the Shell call and cleanup on one worker thread.
  return using((arena) {
    final ole = arena.using(
      DynamicLibrary.open('ole32.dll'),
      (lib) => lib.close(),
    );
    final shell = arena.using(
      DynamicLibrary.open('shell32.dll'),
      (lib) => lib.close(),
    );
    final initialize = ole
        .lookupFunction<
          Int32 Function(Pointer<Void>, Uint32),
          int Function(Pointer<Void>, int)
        >('CoInitializeEx');
    final uninitialize = ole.lookupFunction<Void Function(), void Function()>(
      'CoUninitialize',
    );
    const apartmentThreaded = 0x2;
    const disableOle1Dde = 0x4;
    if (initialize(nullptr, apartmentThreaded | disableOle1Dde) < 0) {
      return false;
    }
    arena.onReleaseAll(uninitialize);

    final name = path.toNativeUtf16(allocator: arena);
    if (!select) return _openDirectory(shell, name, arena);

    final free = ole
        .lookupFunction<
          Void Function(Pointer<Void>),
          void Function(Pointer<Void>)
        >('CoTaskMemFree');
    final parse = shell
        .lookupFunction<
          Int32 Function(
            Pointer<Utf16>,
            Pointer<Void>,
            Pointer<Pointer<Void>>,
            Uint32,
            Pointer<Uint32>,
          ),
          int Function(
            Pointer<Utf16>,
            Pointer<Void>,
            Pointer<Pointer<Void>>,
            int,
            Pointer<Uint32>,
          )
        >('SHParseDisplayName');
    final reveal = shell
        .lookupFunction<
          Int32 Function(Pointer<Void>, Uint32, Pointer<Pointer<Void>>, Uint32),
          int Function(Pointer<Void>, int, Pointer<Pointer<Void>>, int)
        >('SHOpenFolderAndSelectItems');
    final item = arena<Pointer<Void>>();
    if (parse(name, nullptr, item, 0, nullptr) < 0 || item.value == nullptr) {
      return false;
    }
    arena.using(item.value, free);
    // A count of zero tells the Shell to select this absolute PIDL in its parent.
    return reveal(item.value, 0, nullptr, 0) >= 0;
  });
}

bool _openDirectory(DynamicLibrary shell, Pointer<Utf16> name, Arena arena) {
  final execute = shell
      .lookupFunction<
        IntPtr Function(
          IntPtr,
          Pointer<Utf16>,
          Pointer<Utf16>,
          Pointer<Utf16>,
          Pointer<Utf16>,
          Int32,
        ),
        int Function(
          int,
          Pointer<Utf16>,
          Pointer<Utf16>,
          Pointer<Utf16>,
          Pointer<Utf16>,
          int,
        )
      >('ShellExecuteW');
  final verb = 'explore'.toNativeUtf16(allocator: arena);
  const showNormal = 1;
  return execute(0, verb, name, nullptr, nullptr, showNormal) > 32;
}
