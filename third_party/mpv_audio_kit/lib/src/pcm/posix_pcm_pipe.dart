import 'dart:ffi';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'pcm_pipe.dart';

/// Input for the untimed mpv writer. END_FILE, not a transiently empty pipe,
/// determines when to finish reading.
final class PosixPcmPipe implements PcmPipe {
  /// Allocate a process-local stereo stream for one decoder.
  PosixPcmPipe() {
    if (Platform.isMacOS) {
      _openSandboxPipe();
    } else {
      _openDescriptors();
    }
    _available = calloc<Int32>();
    _samples = calloc<Float>(_capacity * 2);
  }

  // The sandbox does not grant the audio writer a second open via /dev/fd.
  // Keep only a FIFO name (never PCM data) in a private container directory.
  void _openSandboxPipe() {
    final folder = Directory.systemTemp.createTempSync('shizuku-pcm-');
    try {
      path = '${folder.path}/stream';
      using((arena) {
        final name = path.toNativeUtf8(allocator: arena);
        const ownerReadWrite = 0x180;
        if (_mkfifo(name, ownerReadWrite) != 0) {
          throw StateError('Cannot create a container decoder FIFO');
        }
        const readNonBlocking = 0x0004;
        const closeOnExec = 0x01000000;
        _reader = _open(name, readNonBlocking | closeOnExec);
        if (_reader < 0) {
          _unlink(name);
          throw StateError('Cannot read the container decoder FIFO');
        }
      });
      _directory = folder;
    } catch (_) {
      folder.deleteSync();
      rethrow;
    }
  }

  void _openDescriptors() {
    final fds = calloc<Int32>(2);
    try {
      if (_pipe(fds) != 0) throw StateError('Cannot create decoder pipe');
      _reader = fds[0];
      _writer = fds[1];
      const setFd = 2;
      const closeOnExec = 1;
      if (_fcntl(_reader, setFd, closeOnExec) < 0 ||
          _fcntl(_writer, setFd, closeOnExec) < 0) {
        _close(_reader);
        _close(_writer);
        throw StateError('Cannot isolate decoder pipe');
      }
      path = '/dev/fd/$_writer';
    } finally {
      calloc.free(fds);
    }
  }

  static const _capacity = 8192;
  late final int _reader;
  int _writer = -1;
  Directory? _directory;
  late final Pointer<Int32> _available;
  late final Pointer<Float> _samples;
  bool _closed = false;

  @override
  late final String path;

  @override
  Float32List? read(int maxFrames) {
    if (_closed) throw StateError('Decoder pipe closed');
    // FIONREAD checks the kernel buffer without blocking the worker. There is
    // exactly one reader, so no other consumer can remove the reported bytes.
    final fionread = Platform.isMacOS ? 0x4004667f : 0x541b;
    if (_ioctl(_reader, fionread, _available) != 0) {
      throw StateError('Cannot inspect decoder pipe');
    }
    final frames = min(min(maxFrames, _capacity), _available.value ~/ 8);
    if (frames <= 0) return null;
    final count = _read(_reader, _samples.cast(), frames * 8);
    if (count <= 0 || count % 8 != 0) {
      throw StateError('Incomplete stereo decoder frame');
    }
    return Float32List.fromList(_samples.asTypedList(count ~/ 4));
  }

  @override
  void close() {
    if (_closed) return;
    _closed = true;
    final folder = _directory;
    if (folder != null) {
      using((arena) => _unlink(path.toNativeUtf8(allocator: arena)));
      try {
        folder.deleteSync();
      } on FileSystemException {
        // Leave unexpected contents untouched. Always unblock the decoder.
      }
    }
    _close(_reader);
    if (_writer >= 0) _close(_writer);
    calloc.free(_available);
    calloc.free(_samples);
  }
}

final _libc = DynamicLibrary.process();
final _mkfifo = _libc
    .lookupFunction<
      Int32 Function(Pointer<Utf8>, Uint16),
      int Function(Pointer<Utf8>, int)
    >('mkfifo');
final _open = _libc
    .lookupFunction<
      Int32 Function(Pointer<Utf8>, Int32),
      int Function(Pointer<Utf8>, int)
    >('open');
final _unlink = _libc
    .lookupFunction<Int32 Function(Pointer<Utf8>), int Function(Pointer<Utf8>)>(
      'unlink',
    );
final _pipe = _libc
    .lookupFunction<
      Int32 Function(Pointer<Int32>),
      int Function(Pointer<Int32>)
    >('pipe');
final _fcntl = _libc
    .lookupFunction<
      Int32 Function(Int32, Int32, VarArgs<(Int32,)>),
      int Function(int, int, int)
    >('fcntl');
final _ioctl = _libc
    .lookupFunction<
      Int32 Function(Int32, UnsignedLong, VarArgs<(Pointer<Int32>,)>),
      int Function(int, int, Pointer<Int32>)
    >('ioctl');
final _read = _libc
    .lookupFunction<
      IntPtr Function(Int32, Pointer<Void>, Size),
      int Function(int, Pointer<Void>, int)
    >('read');
final _close = _libc.lookupFunction<Int32 Function(Int32), int Function(int)>(
  'close',
);
