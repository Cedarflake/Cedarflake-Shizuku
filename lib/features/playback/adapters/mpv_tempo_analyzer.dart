import 'dart:async';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:mpv_audio_kit/mpv_audio_kit.dart' as mpv;
import 'package:path/path.dart' as p;
import 'package:soundtouch_bpm/soundtouch_bpm.dart';

import '../../library/adapters/local_file_access.dart';
import '../application/playback_tempo.dart';

typedef _FileKey = ({String path, int length, int modified});

class MpvTempoAnalyzer implements TempoAnalyzer {
  MpvTempoAnalyzer({Directory? temporaryDirectory})
    : _temporaryDirectory = temporaryDirectory ?? Directory.systemTemp;

  final Directory _temporaryDirectory;
  final _cache = <_FileKey, double?>{};

  @override
  TempoAnalysis analyze(String path) =>
      _MpvTempoAnalysis(path, _cache, _temporaryDirectory);
}

class _MpvTempoAnalysis implements TempoAnalysis {
  _MpvTempoAnalysis(this._path, this._cache, this._temporaryDirectory) {
    result = _run();
  }

  static const _sampleSeconds = 60;
  static const _sampleRate = 22050;
  static const _maxBytes = _sampleSeconds * _sampleRate * 4;
  final String _path;
  final Map<_FileKey, double?> _cache;
  final Directory _temporaryDirectory;
  final _cancelled = Completer<void>();
  mpv.Player? _player;
  SendPort? _detectorCancel;
  @override
  late final Future<double?> result;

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

  Future<double?> _run() async {
    Directory? temporary;
    final deadline = Timer(const Duration(seconds: 15), _requestCancel);
    try {
      final path = _path;
      final key = await Isolate.run(() => _inspect(path));
      if (key == null || _cancelled.isCompleted) return null;
      if (_cache.containsKey(key)) {
        final cached = _cache.remove(key);
        _cache[key] = cached;
        return cached;
      }
      temporary = await _temporaryDirectory.createTemp('shizuku-tempo-');
      if (_cancelled.isCompleted) return null;
      final pcmPath = p.join(temporary.path, 'samples.f32');
      if (!await _decode(pcmPath) || _cancelled.isCompleted) return null;
      final estimate = await _detectOffThread(pcmPath);
      if (_cancelled.isCompleted) return null;
      // File replacement during analysis must not poison the cache.
      if (await Isolate.run(() => _inspect(path)) != key) return null;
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
        'length': '$_sampleSeconds',
        'cache': 'no',
        'demuxer-max-bytes': '4MiB',
        'demuxer-max-back-bytes': '0',
      };
      for (final option in options.entries) {
        if (_cancelled.isCompleted) return false;
        await player.setRawProperty(option.key, option.value);
      }
      if (_cancelled.isCompleted) return false;
      await player.open(mpv.Media(_path));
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
      path: p.normalize(path).toLowerCase(),
      length: stat.size,
      modified: stat.modified.microsecondsSinceEpoch,
    );
  }

  Future<double?> _detectOffThread(String path) async {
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
  static Future<double?> _startDetection(String path, SendPort port) =>
      Isolate.run(() => _detect(path, port));

  static Future<double?> _detect(String path, SendPort ready) async {
    var cancelled = false;
    final cancellation = ReceivePort();
    final subscription = cancellation.listen((_) => cancelled = true);
    ready.send(cancellation.sendPort);
    RandomAccessFile? file;
    SoundTouchBpmDetector? detector;
    try {
      file = File(path).openSync();
      final length = file.lengthSync();
      if (length < _sampleRate * 4 * 10 ||
          length > _maxBytes ||
          length % 4 != 0) {
        return null;
      }
      detector = SoundTouchBpmDetector();
      final bytes = Uint8List(4096 * 4);
      var remaining = length;
      while (remaining > 0) {
        if (cancelled) return null;
        final count = file.readIntoSync(
          bytes,
          0,
          remaining.clamp(0, bytes.length),
        );
        if (count == 0 || count % 4 != 0) return null;
        detector.addSamples(Float32List.view(bytes.buffer, 0, count ~/ 4));
        remaining -= count;
        await Future<void>.delayed(Duration.zero);
      }
      if (cancelled) return null;
      return detector.finish();
    } finally {
      detector?.dispose();
      file?.closeSync();
      await subscription.cancel();
      cancellation.close();
    }
  }
}
