import 'dart:ffi';

import 'package:ffi/ffi.dart';

import '../mpv_bindings.dart' as mpv;

@Native<
  Int32 Function(
    Pointer<mpv.MpvHandle>,
    Pointer<Utf8>,
    Pointer<Void>,
    Pointer<Void>,
  )
>(assetId: 'package:mpv_audio_kit/libmpv', symbol: 'mpv_stream_cb_add_ro')
external int _registerStream(
  Pointer<mpv.MpvHandle> handle,
  Pointer<Utf8> protocol,
  Pointer<Void> context,
  Pointer<Void> open,
);

/// Bind the Windows IMA reader when the host plugin exports it.
int registerImaWave(Pointer<mpv.MpvHandle> handle) {
  const symbol = 'MpvAudioKitOpenImaWave';
  final process = DynamicLibrary.process();
  if (!process.providesSymbol(symbol)) return 0;
  return using((arena) {
    return _registerStream(
      handle,
      'mak-ima'.toNativeUtf8(allocator: arena),
      nullptr,
      process.lookup<Void>(symbol),
    );
  });
}
