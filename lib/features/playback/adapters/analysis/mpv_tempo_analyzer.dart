import 'dart:async';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:bass_bpm/bass_bpm.dart';
import 'package:mpv_audio_kit/mpv_audio_kit.dart' as mpv;
import 'package:path/path.dart' as p;

import '../../../../audio/ima_wave.dart';
import '../../../../audio/local_file_access.dart';
import '../../../../audio/song_identity.dart';
import '../../application/timing/playback_tempo.dart';
import 'kick_detector.dart';
import '../files/local_audio_resources.dart';
import 'phrase_detector.dart';

typedef _FileKey = ({String path, int length, int modified});
typedef _SegmentKey = ({_FileKey file, Duration start, Duration length});

class MpvTempoAnalyzer implements TempoAnalyzer {
  MpvTempoAnalyzer({
    Directory? temporaryDirectory,
    this.canAnalyze = canPrepareAudio,
  }) : _temporaryDirectory = temporaryDirectory ?? Directory.systemTemp;

  final bool Function() canAnalyze;
  final Directory _temporaryDirectory;
  final _cache = <_SegmentKey, TempoEstimate?>{};

  @override
  TempoAnalysis analyze(
    String path, {
    required Duration start,
    required Duration length,
  }) {
    if (start.isNegative ||
        length <= Duration.zero ||
        length > const Duration(seconds: bassBpmMaxSeconds)) {
      throw ArgumentError('Invalid tempo analysis window.');
    }
    return _MpvTempoAnalysis(
      path,
      start,
      length,
      _cache,
      _temporaryDirectory,
      canAnalyze,
    );
  }
}

class _MpvTempoAnalysis implements TempoAnalysis {
  _MpvTempoAnalysis(
    this._path,
    this._start,
    this._length,
    this._cache,
    this._temporaryDirectory,
    this._canAnalyze,
  ) {
    result = _run();
  }

  static const _sampleRate = bassBpmSampleRate;
  static const _maxBytes = bassBpmMaxSeconds * _sampleRate * 4;
  final String _path;
  final bool Function() _canAnalyze;
  final Duration _start;
  final Duration _length;
  final Map<_SegmentKey, TempoEstimate?> _cache;
  final Directory _temporaryDirectory;
  final _cancelled = Completer<void>();
  mpv.Player? _player;
  SendPort? _detectorCancel;
  @override
  late final Future<TempoEstimate?> result;

  void _requestCancel() {
    if (_cancelled.isCompleted) return;
    _cancelled.complete();
    _detectorCancel?.send(null);
    final player = _player;
    // _decode awaits this same disposal future before the job completes.
    if (player != null) player.dispose().ignore();
  }

  @override
  void cancel() => _requestCancel();

  Future<TempoEstimate?> _run() async {
    Directory? temporary;
    final deadline = Timer(const Duration(seconds: 15), _requestCancel);
    try {
      if (!_canAnalyze()) return null;
      final path = _path;
      final file = await Isolate.run(() => _inspect(path));
      if (file == null || _cancelled.isCompleted) return null;
      final key = (file: file, start: _start, length: _length);
      if (_cache.containsKey(key)) {
        final cached = _cache.remove(key);
        _cache[key] = cached;
        return cached;
      }
      temporary = await _temporaryDirectory.createTemp('shizuku-tempo-');
      if (_cancelled.isCompleted || !_canAnalyze()) return null;
      final pcmPath = p.join(temporary.path, 'samples.f32');
      if (!await _decode(pcmPath) || _cancelled.isCompleted) return null;
      if (!_canAnalyze()) return null;
      final estimate = await _detectOffThread(pcmPath);
      if (_cancelled.isCompleted) return null;
      // File replacement during analysis must not poison the cache.
      if (await Isolate.run(() => _inspect(path)) != file) return null;
      if (_cancelled.isCompleted) return null;
      _cache[key] = estimate;
      while (_cache.length > 32) {
        _cache.remove(_cache.keys.first);
      }
      return estimate;
    } catch (error, stack) {
      developer.log(
        'Tempo analysis unavailable',
        name: 'playback.tempo',
        error: error,
        stackTrace: stack,
      );
      return null;
    } finally {
      deadline.cancel();
      try {
        await _player?.dispose();
      } finally {
        _player = null;
        if (temporary != null) await temporary.delete(recursive: true);
      }
    }
  }

  Future<bool> _decode(String output) async {
    mpv.MpvAudioKit.ensureInitialized();
    final player = mpv.Player(
      configuration: const mpv.PlayerConfiguration(resumePlayback: false),
    );
    _player = player;
    final completed = Completer<bool>();
    final done = player.stream.completed.listen((value) {
      if (value && !completed.isCompleted) completed.complete(true);
    });
    final errors = player.stream.error.listen((error) {
      if (error is mpv.EndFileError && !completed.isCompleted) {
        completed.complete(false);
      }
    });
    try {
      // The PCM output is untimed and never opens an audio device.
      final options = {
        'ao': 'pcm',
        'audio-fallback-to-null': 'no',
        'ao-pcm-file': output,
        'ao-pcm-waveheader': 'no',
        'audio-format': 'float',
        'audio-channels': 'mono',
        'audio-samplerate': '$_sampleRate',
        'start': '${_start.inMicroseconds / Duration.microsecondsPerSecond}',
        'length': '${_length.inMicroseconds / Duration.microsecondsPerSecond}',
        'cache': 'no',
        'demuxer-max-bytes': '4MiB',
        'demuxer-max-back-bytes': '0',
      };
      for (final option in options.entries) {
        if (_cancelled.isCompleted) return false;
        await player.setRawProperty(option.key, option.value);
      }
      if (_cancelled.isCompleted) return false;
      final uri = await localPlaybackUri(_path);
      await useLocalAudio(player);
      if (_cancelled.isCompleted || !_canAnalyze()) return false;
      await player.open(mpv.Media(uri));
      if (_cancelled.isCompleted) return false;
      await player.play();
      return await Future.any([
        completed.future,
        _cancelled.future.then((_) => false),
      ]);
    } finally {
      await done.cancel();
      await errors.cancel();
      await player.dispose();
      _player = null;
    }
  }

  static _FileKey? _inspect(String path) {
    if (!p.isAbsolute(path) || !isLocalReadableEntry(path)) return null;
    final stat = File(path).statSync();
    if (stat.type != FileSystemEntityType.file) return null;
    return (
      path: SongIdentity.pathKey(path),
      length: stat.size,
      modified: stat.modified.microsecondsSinceEpoch,
    );
  }

  Future<TempoEstimate?> _detectOffThread(String path) async {
    final ready = ReceivePort();
    final port = ready.sendPort;
    final subscription = ready.listen((message) {
      _detectorCancel = message as SendPort;
      if (_cancelled.isCompleted) _detectorCancel!.send(null);
    });
    try {
      return await _startDetection(path, port);
    } finally {
      await subscription.cancel();
      ready.close();
      _detectorCancel = null;
    }
  }

  // Keep the computation closure outside the instance/listener capture context.
  static Future<TempoEstimate?> _startDetection(String path, SendPort port) =>
      Isolate.run(() => _detect(path, port));

  static Future<TempoEstimate?> _detect(String path, SendPort ready) async {
    var cancelled = false;
    final cancellation = ReceivePort();
    final subscription = cancellation.listen((_) => cancelled = true);
    ready.send(cancellation.sendPort);
    RandomAccessFile? file;
    try {
      file = await File(path).open();
      final length = await file.length();
      if (length < _sampleRate * 4 * 4 ||
          length > _maxBytes ||
          length % 4 != 0 ||
          cancelled) {
        return null;
      }
      final bytes = await file.read(length);
      if (cancelled || bytes.length != length) return null;
      final pcm = Float32List.sublistView(bytes);
      final bpm = pcm.length >= _sampleRate * 10 ? analyzeMono(pcm) : null;
      // Native analysis is bounded and synchronous; cancellation joins its return.
      await Future<void>.delayed(Duration.zero);
      if (cancelled) return null;
      final window = pcm.length > 12 * _sampleRate
          ? Float32List.sublistView(pcm, 0, 12 * _sampleRate)
          : pcm;
      final kicks = detectKicks(window);
      await Future<void>.delayed(Duration.zero);
      if (cancelled) return null;
      final phrasing = detectPhrasing(window, kicks);
      return TempoEstimate(bpm, kicks: kicks, phrasing: phrasing);
    } finally {
      await file?.close();
      await subscription.cancel();
      cancellation.close();
    }
  }
}
