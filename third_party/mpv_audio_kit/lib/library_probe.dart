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

  void _start(Arena arena, {required bool paused}) {
    if (_handle != nullptr) return;
    _handle = _lib.mpvCreate();
    if (_handle == nullptr) throw StateError('Cannot create probe');
    for (final option in {
      'config': 'no',
      if (paused) 'pause': 'yes',
      'terminal': 'no',
      'idle': 'yes',
      'vid': 'no',
      'sid': 'no',
      'audio-display': 'no',
      // Disabling display alone still makes mpv search the directory per file.
      'cover-art-auto': 'no',
      'audio-file-auto': 'no',
      'sub-auto': 'no',
      'access-references': 'no',
      'cache': 'no',
      'ao': 'null',
      if (!paused) 'ao-null-untimed': 'yes',
      if (!paused) 'length': _measure ? '600' : '0.08',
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

  bool _open(Arena arena, String path, {bool paused = false}) {
    if (!RegExp(r'^(?:[A-Za-z]:[\\/]|/|\\\\)').hasMatch(path) ||
        path.contains('\u0000')) {
      throw ArgumentError.value(path);
    }
    _start(arena, paused: paused);
    final args = arena<Pointer<Utf8>>(4);
    args[0] = 'loadfile'.toNativeUtf8(allocator: arena);
    args[1] = path.toNativeUtf8(allocator: arena);
    args[2] = 'replace'.toNativeUtf8(allocator: arena);
    args[3] = nullptr;
    return _lib.mpvCommandAsync(_handle, 1, args) >= 0;
  }

  /// Read stream headers without running the playback clock or measuring EOF.
  static ({
    String? codec,
    int? sampleRate,
    int? channels,
    int? bitrate,
    int? durationMs,
  })?
  describe(String path) {
    final probe = LibraryProbe();
    try {
      return using((arena) {
        if (!probe._open(arena, path, paused: true)) return null;
        String? property(String name) {
          final value = probe._lib.mpvGetPropertyString(
            probe._handle,
            name.toNativeUtf8(allocator: arena),
          );
          if (value == nullptr) return null;
          try {
            return value.toDartString();
          } finally {
            probe._lib.mpvFree(value.cast());
          }
        }

        int? positive(String name, {int scale = 1}) {
          final number = double.tryParse(property(name) ?? '');
          return number != null &&
                  number.isFinite &&
                  number > 0 &&
                  number < 1e10
              ? (number * scale).round()
              : null;
        }

        final clock = Stopwatch()..start();
        while (clock.elapsedMilliseconds < 3000) {
          final ev = probe._lib.mpvWaitEvent(probe._handle, .05).ref;
          switch (ev.eventId) {
            case MpvEventId.mpvEventCommandReply:
              if (ev.error < 0) return null;
            case MpvEventId.mpvEventFileLoaded:
              return (
                codec: property('current-tracks/audio/codec'),
                sampleRate:
                    positive('current-tracks/audio/demux-samplerate') ??
                    positive('audio-params/samplerate'),
                channels:
                    positive('current-tracks/audio/demux-channel-count') ??
                    positive('audio-params/channel-count'),
                bitrate: positive('current-tracks/audio/demux-bitrate'),
                durationMs: positive('duration', scale: 1000),
              );
            case MpvEventId.mpvEventEndFile:
            case MpvEventId.mpvEventShutdown:
              return null;
          }
        }
        return null;
      });
    } finally {
      probe.close();
    }
  }

  ({bool playable, int? durationMs})? inspect(String path) {
    try {
      final result = using((arena) {
        if (!_open(arena, path)) return null;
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
