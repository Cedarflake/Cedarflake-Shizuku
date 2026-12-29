// Copyright 2026 Cedarflake Shizuku contributors.
// Use of this source code is governed by the BSD 3-Clause license in LICENSE.

import 'dart:ffi';

import 'package:ffi/ffi.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpv_audio_kit/src/internals/core_events.dart';
import 'package:mpv_audio_kit/src/internals/event_logic.dart';
import 'package:mpv_audio_kit/src/internals/native_reader.dart';
import 'package:mpv_audio_kit/src/mpv_bindings.dart';

void main() {
  test(
    'native file loads keep the clock and skip embedded cover allocation',
    () async {
      final library = _RecordingLibrary();
      final stop = calloc<Int32>();
      addTearDown(() => calloc.free(stop));
      final events = <MpvIsolateEvent>[];
      final pump = EventLogic(NativeReader(library, nullptr, stop), events.add);

      await pump.dispatch(MpvEventFileLoaded());

      expect(events.whereType<MpvEventFileLoaded>().single.timePos, 2.5);
      expect(library.reads, containsAll(['playlist', 'chapter-list']));
      expect(library.reads, isNot(contains('embedded-cover-art-data')));
    },
  );
}

final class _RecordingLibrary implements MpvLibrary {
  final reads = <String>[];

  @override
  Pointer<Utf8> mpvGetPropertyString(
    Pointer<MpvHandle> ctx,
    Pointer<Utf8> name,
  ) {
    reads.add(name.toDartString());
    return nullptr;
  }

  @override
  int mpvGetProperty(
    Pointer<MpvHandle> ctx,
    Pointer<Utf8> name,
    int format,
    Pointer<Void> data,
  ) {
    final property = name.toDartString();
    reads.add(property);
    if (property == 'time-pos' && format == MpvFormat.mpvFormatDouble) {
      data.cast<Double>().value = 2.5;
      return MpvError.mpvErrorSuccess;
    }
    return MpvError.mpvErrorPropertyUnavailable;
  }

  @override
  void mpvFreeNodeContents(Pointer<MpvNode> node) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
