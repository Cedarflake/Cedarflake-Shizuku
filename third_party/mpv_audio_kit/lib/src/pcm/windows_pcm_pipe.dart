import 'dart:ffi';
import 'dart:math';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'pcm_pipe.dart';

/// Local input for mpv's PCM writer. One worker reads and closes each pipe.
/// Reading only available bytes lets that worker also service pause and close.
final class WindowsPcmPipe implements PcmPipe {
  /// Create one private inbound byte stream for a local decoder.
  WindowsPcmPipe() {
    final random = Random.secure();
    final id = List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    path = r'\\.\pipe\shizuku-pcm-' + id;
    _handle = using(
      (arena) => _create(
        path.toNativeUtf16(allocator: arena),
        0x80001, // FILE_FLAG_FIRST_PIPE_INSTANCE | PIPE_ACCESS_INBOUND
        8, // PIPE_REJECT_REMOTE_CLIENTS, byte mode
        1,
        0,
        64 * 1024,
        0,
        nullptr,
      ),
    );
    if (_handle == -1) throw StateError('Cannot create decoder pipe');
    _count = calloc<Uint32>();
    _buffer = calloc<Float>(_capacity);
  }

  static const _capacity = 16384;

  /// Output path passed to the untimed mpv writer.
  @override
  late final String path;
  late final int _handle;
  late final Pointer<Uint32> _count;
  late final Pointer<Float> _buffer;
  bool _closed = false;

  /// Read up to [maxFrames] complete stereo frames, or null if none are ready.
  @override
  Float32List? read(int maxFrames) {
    if (_closed) throw StateError('Decoder pipe closed');
    if (_peek(_handle, nullptr, 0, nullptr, _count, nullptr) == 0) return null;
    final frames = min(min(_count.value ~/ 8, maxFrames), _capacity ~/ 2);
    if (frames == 0) return null;
    if (_read(_handle, _buffer.cast(), frames * 8, _count, nullptr) == 0 ||
        _count.value != frames * 8) {
      throw StateError('Incomplete stereo decoder frame');
    }
    return Float32List.fromList(_buffer.asTypedList(frames * 2));
  }

  /// Disconnect the writer before releasing the native read buffers.
  @override
  void close() {
    if (_closed) return;
    _closed = true;
    // Unblock an in-flight fwrite before joining the native decoder.
    _disconnect(_handle);
    _release(_handle);
    calloc.free(_count);
    calloc.free(_buffer);
  }
}

final _dll = DynamicLibrary.open('kernel32.dll');
final _create = _dll
    .lookupFunction<
      IntPtr Function(
        Pointer<Utf16>,
        Uint32,
        Uint32,
        Uint32,
        Uint32,
        Uint32,
        Uint32,
        Pointer<Void>,
      ),
      int Function(Pointer<Utf16>, int, int, int, int, int, int, Pointer<Void>)
    >('CreateNamedPipeW');
final _peek = _dll
    .lookupFunction<
      Int32 Function(
        IntPtr,
        Pointer<Void>,
        Uint32,
        Pointer<Uint32>,
        Pointer<Uint32>,
        Pointer<Uint32>,
      ),
      int Function(
        int,
        Pointer<Void>,
        int,
        Pointer<Uint32>,
        Pointer<Uint32>,
        Pointer<Uint32>,
      )
    >('PeekNamedPipe');
final _read = _dll
    .lookupFunction<
      Int32 Function(
        IntPtr,
        Pointer<Void>,
        Uint32,
        Pointer<Uint32>,
        Pointer<Void>,
      ),
      int Function(int, Pointer<Void>, int, Pointer<Uint32>, Pointer<Void>)
    >('ReadFile');
final _disconnect = _dll
    .lookupFunction<Int32 Function(IntPtr), int Function(int)>(
      'DisconnectNamedPipe',
    );
final _release = _dll.lookupFunction<Int32 Function(IntPtr), int Function(int)>(
  'CloseHandle',
);
