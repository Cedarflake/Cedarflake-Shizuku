// SPDX-License-Identifier: LGPL-2.1-or-later
@DefaultAsset('package:soundtouch_bpm/soundtouch_bpm')
library;

import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

export 'src/license.dart' show soundTouchLicense;

/// A single bounded analysis of continuous 22050 Hz mono float PCM.
///
/// Run on a worker isolate. Call [finish] once after the final block and always
/// call [dispose] in a finally block. The native finalizer is a retirement
/// fallback, not the normal resource owner.
final class SoundTouchBpmDetector implements Finalizable {
  factory SoundTouchBpmDetector() {
    final handle = _create();
    if (handle == nullptr) {
      throw const SoundTouchBpmException('create', 4);
    }
    try {
      return SoundTouchBpmDetector._(handle);
    } catch (_) {
      _destroy(handle);
      rethrow;
    }
  }

  SoundTouchBpmDetector._(this._handle) {
    _finalizer.attach(this, _handle, detach: this);
  }

  static const sampleRate = 22050;
  static const maxFramesPerBlock = 4096;
  static const maxAnalysisFrames = sampleRate * 90;

  static final _finalizer = NativeFinalizer(
    Native.addressOf<NativeFunction<Void Function(Pointer<Void>)>>(_destroy),
  );

  Pointer<Void> _handle;
  bool _finished = false;

  /// Inputs one uninterrupted block, with no overlap or duplicated samples.
  void addSamples(Float32List samples) {
    _checkActive();
    RangeError.checkValueInInterval(
      samples.length,
      1,
      maxFramesPerBlock,
      'samples.length',
    );
    final buffer = calloc<Float>(samples.length);
    try {
      buffer.asTypedList(samples.length).setAll(0, samples);
      _checkResult('addSamples', _put(_handle, buffer, samples.length));
    } finally {
      calloc.free(buffer);
    }
  }

  /// Returns SoundTouch's aggregate tempo estimate, or null if unavailable.
  ///
  /// Half-time or double-time estimates and variable tempo are upstream
  /// detection limitations. No harmonic adjustment is applied here.
  double? finish() {
    _checkActive();
    return using((arena) {
      final estimate = arena<Float>();
      _finished = true;
      _checkResult('finish', _get(_handle, estimate));
      final bpm = estimate.value;
      return bpm.isFinite && bpm > 0 ? bpm : null;
    });
  }

  /// Releases this detector immediately; repeated calls are harmless.
  void dispose() {
    if (_handle == nullptr) return;
    _finalizer.detach(this);
    final handle = _handle;
    _handle = nullptr;
    _destroy(handle);
  }

  void _checkActive() {
    if (_handle == nullptr) {
      throw StateError('The BPM detector is disposed.');
    }
    if (_finished) {
      throw StateError('The BPM detector is already finalized.');
    }
  }

  static void _checkResult(String operation, int status) {
    if (status != 0) throw SoundTouchBpmException(operation, status);
  }
}

/// A rejected native operation. Codes match ShizukuBpmStatus in the C header.
final class SoundTouchBpmException implements Exception {
  const SoundTouchBpmException(this.operation, this.status);

  final String operation;
  final int status;

  @override
  String toString() => 'SoundTouchBpmException($operation, status: $status)';
}

@Native<Pointer<Void> Function()>(symbol: 'shizuku_bpm_create')
external Pointer<Void> _create();

@Native<Int32 Function(Pointer<Void>, Pointer<Float>, Uint32)>(
  symbol: 'shizuku_bpm_put',
)
external int _put(Pointer<Void> handle, Pointer<Float> samples, int frames);

@Native<Int32 Function(Pointer<Void>, Pointer<Float>)>(
  symbol: 'shizuku_bpm_get',
)
external int _get(Pointer<Void> handle, Pointer<Float> bpm);

@Native<Void Function(Pointer<Void>)>(symbol: 'shizuku_bpm_destroy')
external void _destroy(Pointer<Void> handle);
