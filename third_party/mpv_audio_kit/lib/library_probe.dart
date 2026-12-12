import 'dart:ffi';

import 'package:ffi/ffi.dart';

import 'src/internals/struct_layout.dart';
import 'src/mpv_bindings.dart';

/// One silent, sequential client per scan. Only local file paths are allowed.
/// A null result means the probe itself was inconclusive.
class LibraryProbe {
  LibraryProbe({this.libraryPath}) : _measure = false;

  LibraryProbe.measureDuration({this.libraryPath}) : _measure = true;

  final bool _measure;
  final String? libraryPath;
  late final _lib = MpvLibrary.open(libraryPath);
  Pointer<MpvHandle> _handle = nullptr;

  void _start(Arena arena) {
    if (_handle != nullptr) return;
    _handle = _lib.mpvCreate();
    if (_handle == nullptr) throw StateError('Cannot create probe');
    for (final option in {
      'config': 'no',
      'terminal': 'no',
      'idle': 'yes',
      'vid': 'no',
      'sid': 'no',
      'audio-display': 'no',
      'audio-file-auto': 'no',
      'sub-auto': 'no',
      'access-references': 'no',
      'cache': 'no',
      'ao': 'null',
      'ao-null-untimed': 'yes',
      'length': _measure ? '600' : '0.08',
      'demuxer': 'lavf',
      'demuxer-lavf-o': 'protocol_whitelist=none',
    }.entries) {
      if (_lib.mpvSetOptionString(
            _handle,
            option.key.toNativeUtf8(allocator: arena),
            option.value.toNativeUtf8(allocator: arena),
          ) <
          0) {
        throw StateError('Cannot set probe option ${option.key}');
      }
    }
    if (_lib.mpvInitialize(_handle) < 0) throw StateError('Cannot start probe');
  }

  ({bool playable, int? durationMs})? inspect(String path) {
    if (!RegExp(r'^(?:[A-Za-z]:[\\/]|/|\\\\)').hasMatch(path) ||
        path.contains('\u0000')) {
      throw ArgumentError.value(path);
    }
    try {
      final result = using((arena) {
        _start(arena);
        final args = arena<Pointer<Utf8>>(4);
        args[0] = 'loadfile'.toNativeUtf8(allocator: arena);
        args[1] = path.toNativeUtf8(allocator: arena);
        args[2] = 'replace'.toNativeUtf8(allocator: arena);
        args[3] = nullptr;
        if (_lib.mpvCommandAsync(_handle, 1, args) < 0) return null;
        final clock = Stopwatch()..start();
        var started = false;
        while (clock.elapsedMilliseconds < 3000) {
          final ev = _lib.mpvWaitEvent(_handle, 0.05).ref;
          switch (ev.eventId) {
            case MpvEventId.mpvEventCommandReply:
              if (ev.error < 0) return null;
            case MpvEventId.mpvEventPlaybackRestart:
              started = true;
            case MpvEventId.mpvEventEndFile:
              if (ev.data == nullptr) return null;
              const layout = StructLayout.lp64;
              final bytes = ev.data.cast<Uint8>();
              final reason = (bytes + layout.endFileReason).cast<Int32>().value;
              final error = (bytes + layout.endFileError).cast<Int32>().value;
              if (!started &&
                  reason == MpvEndFileReason.mpvEndFileReasonError &&
                  !const {
                    MpvError.mpvErrorUnknownFormat,
                    MpvError.mpvErrorUnsupported,
                    MpvError.mpvErrorNothingToPlay,
                  }.contains(error)) {
                return null;
              }
              if (_measure &&
                  (reason != MpvEndFileReason.mpvEndFileReasonEof || !started))
                return null;
              final seconds =
                  (bytes +
                          (_measure
                              ? layout.endFilePosition
                              : layout.endFileDuration))
                      .cast<Double>()
                      .value;
              if (_measure && seconds >= 599) return null;
              return (
                playable: started,
                durationMs: seconds.isFinite && seconds > 0 && seconds < 1e10
                    ? (seconds * 1000).round()
                    : null,
              );
            case MpvEventId.mpvEventShutdown:
              return null;
          }
        }
        return null;
      });
      if (result == null) close();
      return result;
    } catch (_) {
      close();
      rethrow;
    }
  }

  void close() {
    final handle = _handle;
    _handle = nullptr;
    if (handle != nullptr) _lib.mpvTerminateDestroy(handle);
  }
}
