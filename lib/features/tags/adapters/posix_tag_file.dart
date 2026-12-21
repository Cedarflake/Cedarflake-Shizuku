part of 'tag_file.dart';

int _lockTag(String path) {
  final fd = lockPosixFile(path);
  if (fd >= 0) return fd;
  throw switch (fd) {
    -2 => TagFailure.readOnly,
    -3 => TagFailure.busy,
    _ => TagFailure.unavailable,
  };
}

TagFileStamp _posixStamp(String path, int fd) {
  final info = posixFileInfo(path, fd: fd);
  if (info == null || localFileKey(path) != info.key) throw TagFailure.changed;
  if (info.links != 1 || info.mode & 0xf000 != 0x8000) {
    throw TagFailure.unsupported;
  }
  if (info.mode & 0x92 == 0) throw TagFailure.readOnly;
  if (info.size > maxEditableFileBytes) throw TagFailure.tooLarge;
  return (
    key: info.key,
    size: info.size,
    modifiedMs: info.modifiedMs,
    changeTicks: info.changedNs,
    descriptor: fd,
  );
}

T _withPosixFile<T>(String path, T Function(TagFileStamp stamp) run) {
  if (!p.isAbsolute(path) ||
      path.contains('\u0000') ||
      !isLocalReadablePath(path) ||
      FileSystemEntity.typeSync(path, followLinks: false) !=
          FileSystemEntityType.file) {
    throw TagFailure.unavailable;
  }
  final fd = _lockTag(path);
  try {
    return run(_posixStamp(path, fd));
  } finally {
    releasePosixFile(fd);
  }
}

TagFileStamp _replacePosixFile(
  String path,
  TagFileStamp original,
  File staged,
  String stagedKey,
  void Function(File) prepare,
) {
  final source = original.descriptor!;
  prepare(staged);
  if (!isLocalReadablePath(path) ||
      !isLocalReadablePath(staged.path) ||
      _posixStamp(path, source) != original) {
    throw TagFailure.changed;
  }
  final replacement = _lockTag(staged.path);
  try {
    if (_posixStamp(staged.path, replacement).key != stagedKey) {
      throw TagFailure.changed;
    }
    final result = exchangePosixFile(
      path,
      staged.path,
      source,
      replacement,
      original.changeTicks,
    );
    if (result != 0) {
      throw switch (result) {
        -2 => TagFailure.unsupported,
        -3 => TagFailure.changed,
        _ => TagFailure.write,
      };
    }
    final installed = _posixStamp(path, replacement);
    if (installed.key != stagedKey ||
        localFileKey(staged.path) != original.key) {
      throw TagFailure.changed;
    }
    _removeOwnedFile(staged, original.key);
    return installed;
  } finally {
    releasePosixFile(replacement);
  }
}
