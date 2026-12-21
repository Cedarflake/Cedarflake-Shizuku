import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

export 'src/licenses.dart' show bassLicense, bassFxLicense;

const bassBpmSampleRate = 22050;
const bassBpmMaxSeconds = 60;
const _bassVersion = 0x02041203;
const _fxVersion = 0x02040c06;
const _decodeFloatFlags = 0x200000 | 0x100;
const _bpmRange = 40 | (320 << 16);

/// Estimates tempo from at most 60 seconds of continuous 22050 Hz mono PCM.
///
/// Call synchronously on the application's serial analysis worker, never on the
/// UI isolate. The caller must join an in-flight call before retiring its worker.
/// BASS device 0 is reserved for this capability; simultaneous analyses or other
/// users of that device are rejected instead of taking over their resources.
///
/// Returns null for empty input or an unavailable estimate. No octave correction
/// is applied. Source decoding, cancellation and result policy belong to callers.
double? analyzeMono(Float32List samples, {int sampleRate = bassBpmSampleRate}) {
  if (sampleRate != bassBpmSampleRate) {
    throw ArgumentError.value(sampleRate, 'sampleRate', 'Expected 22050 Hz.');
  }
  RangeError.checkValueInInterval(
    samples.length,
    0,
    sampleRate * bassBpmMaxSeconds,
    'samples.length',
  );
  for (var index = 0; index < samples.length; index++) {
    if (!samples[index].isFinite) {
      throw ArgumentError('Non-finite PCM sample at index $index.');
    }
  }
  if (samples.isEmpty) return null;
  if (!const [
    Abi.windowsX64,
    Abi.linuxX64,
    Abi.linuxArm64,
    Abi.macosX64,
    Abi.macosArm64,
  ].contains(Abi.current())) {
    throw UnsupportedError('Unsupported BASS ABI: ${Abi.current()}.');
  }

  // BASS FX links against the base library in the same application bundle.
  final bassVersion = _getBassVersion();
  if (bassVersion != _bassVersion) {
    throw StateError('Unexpected BASS version: $bassVersion.');
  }
  final fxVersion = _getFxVersion();
  if (fxVersion != _fxVersion) {
    throw StateError('Unexpected BASS FX version: $fxVersion.');
  }

  final byteLength = 44 + samples.lengthInBytes;
  final buffer = calloc<Uint8>(byteLength);
  var initialized = false;
  var stream = 0;
  try {
    _writeWave(buffer.asTypedList(byteLength), samples, sampleRate);
    if (_initialize(0, sampleRate, 0, nullptr, nullptr) == 0) {
      throw BassBpmException('initialize', _errorCode());
    }
    initialized = true;
    stream = _createStream(
      1,
      buffer.cast<Void>(),
      0,
      byteLength,
      _decodeFloatFlags,
    );
    if (stream == 0) throw BassBpmException('createStream', _errorCode());
    final bpm = _decodeBpm(
      stream,
      0,
      samples.length / sampleRate,
      _bpmRange,
      0,
      nullptr,
      nullptr,
    );
    final error = _errorCode();
    if (error != 0) throw BassBpmException('analyze', error);
    return bpm.isFinite && bpm >= 40 && bpm <= 320 ? bpm : null;
  } finally {
    try {
      if (stream != 0) {
        try {
          _freeBpm(stream);
        } finally {
          _freeStream(stream);
        }
      }
    } finally {
      try {
        if (initialized) _freeBass();
      } finally {
        calloc.free(buffer);
      }
    }
  }
}

void _writeWave(Uint8List bytes, Float32List samples, int sampleRate) {
  final header = ByteData.sublistView(bytes, 0, 44);
  bytes.setRange(0, 4, const [0x52, 0x49, 0x46, 0x46]);
  header.setUint32(4, bytes.length - 8, Endian.little);
  bytes.setRange(8, 16, const [0x57, 0x41, 0x56, 0x45, 0x66, 0x6d, 0x74, 0x20]);
  header.setUint32(16, 16, Endian.little);
  header.setUint16(20, 3, Endian.little);
  header.setUint16(22, 1, Endian.little);
  header.setUint32(24, sampleRate, Endian.little);
  header.setUint32(28, sampleRate * 4, Endian.little);
  header.setUint16(32, 4, Endian.little);
  header.setUint16(34, 32, Endian.little);
  bytes.setRange(36, 40, const [0x64, 0x61, 0x74, 0x61]);
  header.setUint32(40, samples.lengthInBytes, Endian.little);
  bytes.setRange(
    44,
    bytes.length,
    samples.buffer.asUint8List(samples.offsetInBytes, samples.lengthInBytes),
  );
}

final class BassBpmException implements Exception {
  const BassBpmException(this.operation, this.code);

  final String operation;
  final int code;

  @override
  String toString() => 'BassBpmException($operation, code: $code)';
}

@Native<Uint32 Function()>(
  assetId: 'package:bass_bpm/bass.dll',
  symbol: 'BASS_GetVersion',
)
external int _getBassVersion();

@Native<Uint32 Function()>(
  assetId: 'package:bass_bpm/bass_fx.dll',
  symbol: 'BASS_FX_GetVersion',
)
external int _getFxVersion();

@Native<Int32 Function(Int32, Uint32, Uint32, Pointer<Void>, Pointer<Void>)>(
  assetId: 'package:bass_bpm/bass.dll',
  symbol: 'BASS_Init',
)
external int _initialize(
  int device,
  int frequency,
  int flags,
  Pointer<Void> window,
  Pointer<Void> clsid,
);

@Native<Int32 Function()>(
  assetId: 'package:bass_bpm/bass.dll',
  symbol: 'BASS_ErrorGetCode',
)
external int _errorCode();

@Native<Uint32 Function(Uint32, Pointer<Void>, Uint64, Uint64, Uint32)>(
  assetId: 'package:bass_bpm/bass.dll',
  symbol: 'BASS_StreamCreateFile',
)
external int _createStream(
  int fileType,
  Pointer<Void> file,
  int offset,
  int length,
  int flags,
);

@Native<
  Float Function(
    Uint32,
    Double,
    Double,
    Uint32,
    Uint32,
    Pointer<Void>,
    Pointer<Void>,
  )
>(assetId: 'package:bass_bpm/bass_fx.dll', symbol: 'BASS_FX_BPM_DecodeGet')
external double _decodeBpm(
  int stream,
  double start,
  double end,
  int minMaxBpm,
  int flags,
  Pointer<Void> progress,
  Pointer<Void> user,
);

@Native<Int32 Function(Uint32)>(
  assetId: 'package:bass_bpm/bass_fx.dll',
  symbol: 'BASS_FX_BPM_Free',
)
external int _freeBpm(int stream);

@Native<Int32 Function(Uint32)>(
  assetId: 'package:bass_bpm/bass.dll',
  symbol: 'BASS_StreamFree',
)
external int _freeStream(int stream);

@Native<Int32 Function()>(
  assetId: 'package:bass_bpm/bass.dll',
  symbol: 'BASS_Free',
)
external int _freeBass();
