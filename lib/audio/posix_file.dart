import 'dart:ffi';

import 'package:ffi/ffi.dart';

final class _FileInfo extends Struct {
  @Int64()
  external int device;
  @Int64()
  external int inode;
  @Int64()
  external int size;
  @Int64()
  external int modifiedMs;
  @Int64()
  external int changedNs;
  @Int64()
  external int links;
  @Int64()
  external int mode;
  @Int64()
  external int birthNs;
  @Int64()
  external int modifiedNs;
}

@Native<Int32 Function(Pointer<Utf8>, Int32, Pointer<_FileInfo>)>(
  symbol: 'shizuku_inspect',
)
external int _inspect(Pointer<Utf8> path, int fd, Pointer<_FileInfo> result);

@Native<Int32 Function(Pointer<Utf8>)>(symbol: 'shizuku_lock')
external int _lock(Pointer<Utf8> path);

@Native<Void Function(Int32)>(symbol: 'shizuku_release')
external void releasePosixFile(int fd);

@Native<Int32 Function(Pointer<Utf8>, Pointer<Utf8>, Int32, Int32, Int64)>(
  symbol: 'shizuku_exchange',
)
external int _exchange(
  Pointer<Utf8> path,
  Pointer<Utf8> staged,
  int original,
  int update,
  int changed,
);

typedef PosixFileInfo = ({
  String key,
  int size,
  int modifiedMs,
  int changedNs,
  int links,
  int mode,
  int? birthNs,
  int modifiedNs,
});

PosixFileInfo? posixFileInfo(String path, {int fd = -1}) => using((arena) {
  final buffer = arena<_FileInfo>();
  if (_inspect(path.toNativeUtf8(allocator: arena), fd, buffer) != 0 ||
      buffer.ref.inode == 0) {
    return null;
  }
  final value = buffer.ref;
  return (
    key: 'posix:${value.device}:${value.inode}',
    size: value.size,
    modifiedMs: value.modifiedMs,
    changedNs: value.changedNs,
    links: value.links,
    mode: value.mode,
    birthNs: value.birthNs > 0 ? value.birthNs : null,
    modifiedNs: value.modifiedNs,
  );
});

bool posixPathAbsent(String path) => using(
  (arena) =>
      _inspect(path.toNativeUtf8(allocator: arena), -1, arena<_FileInfo>()) ==
      2,
);

int lockPosixFile(String path) =>
    using((arena) => _lock(path.toNativeUtf8(allocator: arena)));

int exchangePosixFile(
  String path,
  String staged,
  int original,
  int update,
  int changed,
) => using(
  (arena) => _exchange(
    path.toNativeUtf8(allocator: arena),
    staged.toNativeUtf8(allocator: arena),
    original,
    update,
    changed,
  ),
);
