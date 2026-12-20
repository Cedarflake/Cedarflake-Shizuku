import 'dart:collection';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:mpv_audio_kit/mpv_audio_kit.dart' show ReplayGain;
import 'package:mpv_audio_kit/pcm_reader.dart';

import '../../../../audio/ima_wave.dart';
import '../../../../audio/local_file_access.dart';
import '../../domain/playback_state.dart';

const mixRate = 48000;
int mixFrames(Duration d) => (d.inMicroseconds * mixRate / 1000000).round();
Duration mixTime(int frames) =>
    Duration(microseconds: (frames * 1000000 / mixRate).round());

/// Stereo PCM belongs to the mix isolate. Only the unread tail is retained.
final class MixInput {
  MixInput({
    required this.token,
    required this.track,
    required this._gain,
    Duration start = Duration.zero,
  }) : cursor = mixFrames(start) {
    _source = _stamp();
    _imaWave = imaWaveDurationMs(path) != null;
    _decoder = _open();
  }

  final int token;
  final PlaybackTrack track;
  String get path => track.path;
  late final (DateTime, int) _source;
  late final bool _imaWave;
  ReplayGain _gain;
  int cursor;
  late PcmReader _decoder;

  (DateTime, int) _stamp() {
    if (isLocalReadablePath(path)) {
      final file = FileStat.statSync(path);
      if (file.type == FileSystemEntityType.file) {
        return (file.modified, file.size);
      }
    }
    throw const FileSystemException('Audio file unavailable');
  }

  PcmReader _open() => PcmReader(
    path,
    sampleRate: mixRate,
    replayGain: _gain,
    start: mixTime(cursor),
    imaWave: _imaWave,
  );

  final _chunks = ListQueue<Float32List>();
  int _offset = 0;
  int _available = 0;
  int get available => _available;
  bool get ended => _decoder.drained;
  bool get exhausted => ended && available == 0;
  // Use the library's measured end for seeking and preloading until the
  // decoder provides the exact number of remaining frames.
  int get length => ended
      ? cursor + available
      : mixFrames(track.measuredDuration ?? _decoder.duration);
  final _starved = Stopwatch();

  void setReplayGain(ReplayGain gain) {
    if (gain == _gain || exhausted) return;
    // mpv applies ReplayGain before writing to the pipe. A property update
    // cannot correct already rendered frames, including a fully decoded tail.
    // Never redirect a gain change to a replacement file or discard an
    // offline track's buffered audio.
    try {
      if (_stamp() != _source) return;
    } on FileSystemException {
      return;
    }
    close();
    _gain = gain;
    _decoder = _open();
  }

  /// Bound work per pull even when a local file decodes faster than real time.
  void fill(int target) {
    for (var i = 0; i < 16 && !ended && available < target; i++) {
      final pcm = _decoder.read(target - available);
      if (pcm == null) {
        if (ended) {
          _decoder.close();
        } else if (available == 0) {
          _starved.start();
          if (_starved.elapsed > const Duration(seconds: 5)) {
            throw const FormatException('Decoder stopped producing audio');
          }
        }
        break;
      }
      _starved
        ..stop()
        ..reset();
      _chunks.add(pcm);
      _available += pcm.length ~/ 2;
    }
  }

  void copyTo(Float32List dest) {
    final frames = dest.length ~/ 2;
    assert(frames <= available);
    var at = 0;
    while (at < dest.length) {
      final chunk = _chunks.first;
      final n = math.min(chunk.length - _offset, dest.length - at);
      dest.setRange(at, at + n, chunk, _offset);
      _offset += n;
      at += n;
      if (_offset == chunk.length) {
        _chunks.removeFirst();
        _offset = 0;
      }
    }
    cursor += frames;
    _available -= frames;
  }

  void close() {
    _decoder.close();
    _chunks.clear();
    _offset = 0;
    _available = 0;
  }
}
