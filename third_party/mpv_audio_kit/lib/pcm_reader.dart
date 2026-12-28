import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'src/internals/ima_wave_stream.dart';
import 'src/internals/struct_layout.dart';
import 'src/mpv_bindings.dart';
import 'src/pcm/pcm_pipe.dart';
import 'src/pcm/posix_pcm_pipe.dart';
import 'src/pcm/windows_pcm_pipe.dart';
import 'src/types/enums/replay_gain.dart';

/// Pull stereo float frames on a worker isolate. This decoder has no playback
/// clock, hardware output, filter taps, network sources or temporary files.
final class PcmReader {
  /// Open a local source at its media offset without starting a timed output.
  PcmReader(
    String path, {
    required int sampleRate,
    Duration start = Duration.zero,
    ReplayGain replayGain = ReplayGain.no,
    bool imaWave = false,
  }) {
    final local = Platform.isWindows
        ? RegExp(r'^(?:[A-Za-z]:[\\/]|\\\\)').hasMatch(path)
        : (Platform.isLinux || Platform.isMacOS) &&
              path.startsWith('/') &&
              !path.startsWith('//');
    if (!local ||
        path.contains('\u0000') ||
        start.isNegative ||
        sampleRate <= 0) {
      throw ArgumentError('Invalid local PCM source');
    }
    _pipe = Platform.isWindows ? WindowsPcmPipe() : PosixPcmPipe();
    try {
      _handle = _lib.mpvCreate();
      if (_handle == nullptr) throw StateError('Cannot create decoder');
      using((arena) {
        Pointer<Utf8> text(String s) => s.toNativeUtf8(allocator: arena);
        for (final option in {
          'config': 'no',
          'pause': 'yes',
          'terminal': 'no',
          'idle': 'yes',
          'vid': 'no',
          'sid': 'no',
          'audio-display': 'no',
          'cover-art-auto': 'no',
          'audio-file-auto': 'no',
          'sub-auto': 'no',
          'access-references': 'no',
          'demuxer': 'lavf',
          'demuxer-lavf-o': 'protocol_whitelist=none',
          'cache': 'no',
          'demuxer-max-bytes': '4MiB',
          'demuxer-max-back-bytes': '0',
          'gapless-audio': 'no',
          'ao': 'pcm',
          'audio-fallback-to-null': 'no',
          'ao-pcm-file': _pipe.path,
          'ao-pcm-waveheader': 'no',
          'audio-buffer': '0.04',
          'audio-format': 'float',
          'audio-channels': 'stereo',
          'audio-samplerate': '$sampleRate',
          'replaygain': replayGain.mpvValue,
          if (start > Duration.zero)
            'start': (start.inMicroseconds / 1e6).toStringAsFixed(6),
        }.entries) {
          if (_lib.mpvSetOptionString(
                _handle,
                text(option.key),
                text(option.value),
              ) <
              0) {
            throw StateError('Unsupported PCM option ${option.key}');
          }
        }
        if (_lib.mpvInitialize(_handle) < 0 ||
            (imaWave && registerImaWave(_handle) < 0)) {
          throw StateError('Cannot initialize decoder');
        }
        final args = arena<Pointer<Utf8>>(4);
        args[0] = text('loadfile');
        args[1] = text(imaWave ? 'mak-ima://$path' : path);
        args[2] = text('replace');
        args[3] = nullptr;
        if (_lib.mpvCommandAsync(_handle, 1, args) < 0) {
          throw const FormatException('Cannot load audio');
        }
      });
    } catch (_) {
      close();
      rethrow;
    }
  }

  final _lib = MpvLibrary.open();
  late final PcmPipe _pipe;
  Pointer<MpvHandle> _handle = nullptr;
  bool _ended = false;
  bool _drained = false;
  Duration _duration = Duration.zero;

  /// Container duration after load, or zero while unknown.
  Duration get duration => _duration;

  /// True only after EOF and consumption of the final partial block.
  bool get drained => _drained;

  void _resume() {
    using((arena) {
      final seconds = arena<Double>();
      if (_lib.mpvGetProperty(
                _handle,
                'duration'.toNativeUtf8(allocator: arena),
                MpvFormat.mpvFormatDouble,
                seconds.cast(),
              ) >=
              0 &&
          seconds.value.isFinite &&
          seconds.value > 0 &&
          seconds.value < 1e10) {
        _duration = Duration(microseconds: (seconds.value * 1e6).round());
      }
      if (_lib.mpvSetPropertyString(
            _handle,
            'pause'.toNativeUtf8(allocator: arena),
            'no'.toNativeUtf8(allocator: arena),
          ) <
          0) {
        throw StateError('Cannot start decoder');
      }
    });
  }

  /// Null means pending input until [drained]. An END_FILE may still have
  /// a final partial block in the pipe.
  Float32List? read(int maxFrames) {
    if (_drained) return null;
    if (_handle == nullptr || maxFrames <= 0) {
      throw StateError('Invalid decoder read');
    }
    while (!_ended) {
      final event = _lib.mpvWaitEvent(_handle, 0).ref;
      if (event.eventId == MpvEventId.mpvEventNone) break;
      switch (event.eventId) {
        case MpvEventId.mpvEventCommandReply:
          if (event.error < 0) {
            throw const FormatException('Decoder command rejected');
          }
        case MpvEventId.mpvEventFileLoaded:
          _resume();
        case MpvEventId.mpvEventEndFile:
          final data = event.data.cast<Uint8>();
          final reason = (data + StructLayout.lp64.endFileReason)
              .cast<Int32>()
              .value;
          if (reason != MpvEndFileReason.mpvEndFileReasonEof) {
            throw const FormatException('Cannot decode audio');
          }
          _ended = true;
        case MpvEventId.mpvEventShutdown:
          throw StateError('Decoder shut down');
      }
    }
    final block = _pipe.read(maxFrames);
    if (_ended && block == null) _drained = true;
    return block;
  }

  /// Cancel any pending write and join this client on the owning worker.
  void close() {
    _pipe.close();
    final handle = _handle;
    if (handle == nullptr) return;
    _lib.mpvTerminateDestroy(handle);
    _handle = nullptr;
  }
}
