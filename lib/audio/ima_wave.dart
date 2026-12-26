import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

const _durationSymbol = 'MpvAudioKitImaWaveDurationMs';
final _process = DynamicLibrary.process();
final _duration = Platform.isWindows && _process.providesSymbol(_durationSymbol)
    ? _process.lookupFunction<
        Int64 Function(Pointer<Utf16>),
        int Function(Pointer<Utf16>)
      >(_durationSymbol)
    : null;

/// Called on the scan worker. The native reader validates the first IMA block
/// with the same Windows codec that feeds the seekable libmpv stream.
int? imaWaveDurationMs(String path) {
  final probe = _duration;
  if (probe == null || !path.toLowerCase().endsWith('.wav')) return null;
  return using((arena) {
    final ms = probe(path.toNativeUtf16(allocator: arena));
    return ms > 0 ? ms : null;
  });
}
