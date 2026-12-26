import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:mpv_audio_kit/mpv_audio_kit.dart' as mpv;

// Shizuku supplies local audio, including WAV returned by mak-ima. The native
// playlist probe reserves a large parser for each open and aborts on OOM.
Future<void> useLocalAudio(mpv.Player player) =>
    player.setRawProperty('demuxer', 'lavf');

// Reserve headroom for the active player and compositor before starting
// optional work. Windows can run out of commit even with free physical RAM.
bool canPrepareAudio() => _hasCommit(512 * 1024 * 1024);
bool canOpenAudio() => _hasCommit(128 * 1024 * 1024);

bool _hasCommit(int minimum) {
  final read = _readStatus;
  if (read == null) return true;
  return using((arena) {
    final status = arena<_MemoryStatus>();
    status.ref.length = sizeOf<_MemoryStatus>();
    return read(status) == 0 || status.ref.availableCommit >= minimum;
  });
}

final _readStatus = Platform.isWindows
    ? DynamicLibrary.open('kernel32.dll').lookupFunction<
        Int32 Function(Pointer<_MemoryStatus>),
        int Function(Pointer<_MemoryStatus>)
      >('GlobalMemoryStatusEx')
    : null;

// MEMORYSTATUSEX, including the trailing virtual-address-space counters.
final class _MemoryStatus extends Struct {
  @Uint32()
  external int length;
  @Uint32()
  external int load;
  @Uint64()
  external int totalPhysical;
  @Uint64()
  external int availablePhysical;
  @Uint64()
  external int commitLimit;
  @Uint64()
  external int availableCommit;
  @Array(3)
  external Array<Uint64> virtualMemory;
}
