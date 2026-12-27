import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:cedarflake_shizuku/app/bootstrap/library_session.dart';
import 'package:cedarflake_shizuku/app/library_playback.dart';
import 'package:cedarflake_shizuku/app/presentation/shizuku_app.dart';
import 'package:cedarflake_shizuku/app/window/file_explorer.dart';
import 'package:cedarflake_shizuku/app/window/native_window_backend.dart';
import 'package:cedarflake_shizuku/app/window/window_controller.dart';
import 'package:cedarflake_shizuku/features/library/adapters/files/local_song_file_reader.dart';
import 'package:cedarflake_shizuku/features/library/adapters/catalog/sqlite_library_gateway.dart';
import 'package:cedarflake_shizuku/features/library/application/library_controller.dart';
import 'package:cedarflake_shizuku/features/playback/adapters/mpv/mpv_playback_backend.dart';
import 'package:cedarflake_shizuku/features/playback/adapters/desktop/desktop_output_devices.dart';
import 'package:cedarflake_shizuku/features/playback/adapters/desktop/desktop_system_media.dart';
import 'package:cedarflake_shizuku/features/playback/adapters/files/local_listening_details_reader.dart';
import 'package:cedarflake_shizuku/features/playback/adapters/preferences/native_lyric_offset_store.dart';
import 'package:cedarflake_shizuku/features/playback/application/ports/playback_backend.dart';
import 'package:cedarflake_shizuku/features/playback/application/audio/playback_audio.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_controller.dart';
import 'package:cedarflake_shizuku/features/playback/application/listening/listening_controller.dart';
import 'package:cedarflake_shizuku/features/playback/application/listening/playback_recovery.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_session.dart';
import 'package:cedarflake_shizuku/features/playback/application/system_media_binding.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_state.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mpv_audio_kit/pcm_reader.dart';
import 'package:path/path.dart' as p;
import 'package:window_manager/window_manager.dart' as desktop;

import '../test/support/silent_wav.dart';

Future<PlaybackBackend> _createBackend() {
  const useNullOutput = bool.fromEnvironment('SHIZUKU_TEST_NULL_AUDIO');
  return MpvPlaybackBackend.create(audioDriver: useNullOutput ? 'null' : null);
}

Future<Directory> _scratch(String prefix) async {
  final dir = await Directory.systemTemp.createTemp(prefix);
  return Directory(await dir.resolveSymbolicLinks());
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  if (Platform.isLinux) {
    testWidgets(
      'MPRIS reports the live clock and seeks relative to a paused position',
      (_) async {
        final dir = await _scratch('shizuku-mpris-');
        addTearDown(() => dir.delete(recursive: true));
        final file = await File(p.join(dir.path, 'clock.wav'))
            .writeAsBytes(silentWav(seconds: 35));
        final player = PlaybackController(_createBackend, initialVolume: 0);
        final session = PlaybackSession(player);
        final listening = ListeningController(
          player,
          const LocalListeningDetailsReader(),
          const NativeLyricOffsetStore(),
        );
        final binding = SystemMediaBinding(
          session,
          listening,
          DesktopSystemMedia(),
        );
        try {
          await session.playTrack(
            PlaybackTrack(path: file.path, title: 'Clock'),
          );
          await until(
            () =>
                player.snapshot.canSeek &&
                player.snapshot.position.inMilliseconds > 500,
          );
          final before = await _mprisPosition();
          await Future<void>.delayed(const Duration(milliseconds: 650));
          expect(await _mprisPosition(), greaterThan(before + 250000));
          await _mpris('$_mprisPlayer.Pause');
          await until(() => player.snapshot.phase == PlaybackPhase.paused);
          final paused = player.snapshot.position;
          final seeks = player.snapshot.completedSeeks;
          await _mpris('$_mprisPlayer.Seek', ['15000000']);
          await until(() => player.snapshot.completedSeeks > seeks);
          expect(player.snapshot.phase, PlaybackPhase.paused);
          expect(
            (player.snapshot.position - paused).inMilliseconds,
            closeTo(15000, 120),
          );
          expect(
            await _mprisPosition(),
            closeTo(player.snapshot.position.inMicroseconds, 120000),
          );
        } finally {
          await binding.retire();
          await listening.retire();
          listening.dispose();
          await session.retire();
          session.dispose();
          player.dispose();
        }
      },
    );
  }
  testWidgets(
    'native playback keeps one output across repeated queue entries',
    (tester) async {
      final dir = await _scratch('shizuku-continuous-');
      addTearDown(() => dir.delete(recursive: true));
      final first = await File(p.join(dir.path, 'first.wav'))
          .writeAsBytes(silentWav(seconds: 3));
      final second = await File(p.join(dir.path, 'second.wav'))
          .writeAsBytes(silentWav(seconds: 4, sampleRate: 44100));
      final a = PlaybackTrack(path: first.path, title: 'A');
      final b = PlaybackTrack(path: second.path, title: 'B');
      var opened = 0;
      final playback = PlaybackController(() {
        opened++;
        return _createBackend();
      }, initialVolume: 0);
      final session = PlaybackSession(playback);
      try {
        final audio = playback.audio;
        audio.setRate(1.5);
        audio.setLoudness(LoudnessMode.track);
        final eq = audio.equalizer.value;
        audio.setEqualizer(eq.update(null, eq.global.adjust(3, 2)));
        await session.playCollection(() async => [a, b, b], selected: a);
        await until(() => playback.snapshot.phase == PlaybackPhase.playing);
        await until(() => playback.dynamics.value?.features != null);
        expect(playback.dynamics.value!.levelDb.isFinite, isTrue);
        await until(
          () =>
              session.currentIndex == 1 &&
              playback.snapshot.phase == PlaybackPhase.playing,
        );
        expect(opened, 1);
        expect(playback.snapshot.track, b);
        await until(() => audio.sampleRate.value == 44100);
        expect(playback.snapshot.rate, 1.5);
        audio.setPreservePitch(false);
        audio.setRate(2);
        await until(
          () =>
              session.currentIndex == 2 &&
              playback.snapshot.phase == PlaybackPhase.playing,
        );
        expect(opened, 1);
        expect(session.canPrevious, isTrue);
        await session.togglePlaying();
        await until(() => playback.snapshot.phase == PlaybackPhase.paused);
        await playback.seekBy(const Duration(seconds: 15));
        expect(playback.snapshot.position, playback.snapshot.duration);
        await session.togglePlaying();
        await until(
          () =>
              playback.snapshot.phase == PlaybackPhase.playing &&
              playback.snapshot.position < const Duration(seconds: 2),
        );
        expect(playback.snapshot.failure, isNull);
        await session.previous();
        await until(
          () =>
              session.currentIndex == 1 &&
              playback.snapshot.phase == PlaybackPhase.playing,
        );
        await playback.seekBy(const Duration(seconds: 15));
        await until(
          () =>
              session.currentIndex == 2 &&
              playback.snapshot.phase == PlaybackPhase.playing,
        );
        expect(playback.snapshot.failure, isNull);
      } finally {
        await session.retire();
        session.dispose();
        playback.dispose();
      }
    },
  );
  testWidgets('the bundled IMA decoder supplies every frame inside the host', (
    tester,
  ) async {
    final folder = await _scratch('shizuku-blocks-');
    addTearDown(() => folder.delete(recursive: true));
    final path = p.join(folder.path, 'blocks.wav');
    await File(path).writeAsBytes(silentImaWave());
    final count = await Isolate.run(() {
      final decoder = PcmReader(path, sampleRate: 32000);
      try {
        var count = 0;
        final clock = Stopwatch()..start();
        while (!decoder.drained) {
          final block = decoder.read(4096);
          if (clock.elapsed > const Duration(seconds: 5)) {
            throw TimeoutException('IMA decoder stopped after $count frames');
          }
          if (block == null) {
            sleep(const Duration(milliseconds: 1));
          } else {
            count += block.length ~/ 2;
          }
        }
        return count;
      } finally {
        decoder.close();
      }
    });
    expect(count, 64 * 2041);
  });

  testWidgets(
    'crossfade advances on audible overlap and reuses a single output',
    (tester) async {
      final dir = await _scratch('shizuku-overlap-');
      addTearDown(() => dir.delete(recursive: true));
      final recording = await File(p.join(dir.path, '录音.wav'))
          .writeAsBytes(silentImaWave());
      final pcm = await File(p.join(dir.path, 'second.wav'))
          .writeAsBytes(silentWav(seconds: 4, sampleRate: 44100));
      final clip = await File(p.join(dir.path, 'clip.wav'))
          .writeAsBytes(shortWav());
      final short = PlaybackTrack(path: clip.path, title: 'Clip');
      // The sandboxed macOS host cannot read arbitrary files in the checkout.
      final bytes = Platform.isMacOS
          ? silentWav(seconds: 3)
          : await File('test/fixtures/audio_metadata/tagged.flac')
                .readAsBytes();
      // STREAMINFO claims one second, but all three seconds are decodable.
      if (!Platform.isMacOS) ByteData.sublistView(bytes).setUint32(22, 48000);
      final copy = await File(
        p.join(dir.path, Platform.isMacOS ? 'three.wav' : 'short-tag.flac'),
      ).writeAsBytes(bytes);
      final corrected = PlaybackTrack(
        path: copy.path,
        title: 'Measured',
        measuredDuration: const Duration(seconds: 3),
      );
      final a = PlaybackTrack(path: recording.path, title: 'A');
      final b = PlaybackTrack(path: pcm.path, title: 'B');
      var opened = 0;
      final player = PlaybackController(() {
        opened++;
        return _createBackend();
      }, initialVolume: 0);
      final session = PlaybackSession(player);
      Duration? atHandoff;
      final visits = <int>[];
      player.addListener(() {
        final index = session.currentIndex;
        if (index != null && visits.lastOrNull != index) visits.add(index);
        if (index == 1) {
          atHandoff ??= player.snapshot.position;
        }
      });
      try {
        player.audio.setCrossfade(enabled: true);
        await session.playCollection(
          () async => [a, b, a, short, short, corrected],
          selected: a,
        );
        await until(() => player.snapshot.phase == PlaybackPhase.playing);
        expect(player.snapshot.track, a);
        await player.seek(const Duration(milliseconds: 2500));
        await until(() => session.currentIndex == 1);
        // The shorter recording lasts four seconds. Its one-second fade
        // changes the visible occurrence halfway through the overlap.
        expect(
          atHandoff,
          greaterThanOrEqualTo(const Duration(milliseconds: 490)),
        );
        expect(atHandoff, lessThan(const Duration(seconds: 1)));
        await session.next();
        await until(() => session.currentIndex == 2);
        expect(player.snapshot.track, a);
        // Both short occurrences fit inside one output buffer. Neither can
        // close the stream before the next decoder has been requested.
        await player.seek(const Duration(milliseconds: 3100));
        await until(() => session.currentIndex == 5);
        expect(visits, [0, 1, 2, 3, 4, 5]);
        expect(opened, 1);
        expect(session.snapshot.failedIds, isEmpty);
        await player.seek(const Duration(seconds: 2));
        await until(
          () =>
              player.snapshot.phase == PlaybackPhase.playing &&
              player.snapshot.position > const Duration(milliseconds: 2150),
        );
        await player.seekBy(const Duration(seconds: 15));
        await until(() => player.snapshot.phase == PlaybackPhase.completed);
        expect(player.snapshot.failure, isNull);
        await session.togglePlaying();
        await until(() => player.snapshot.phase == PlaybackPhase.playing);
        expect(player.snapshot.position, lessThan(const Duration(seconds: 1)));
      } finally {
        await session.retire();
        session.dispose();
        player.dispose();
      }
    },
  );
  testWidgets(
    'crossfade keeps advancing when speed changes after a paused seek',
    (tester) async {
      final dir = await _scratch('shizuku-speed-');
      addTearDown(() => dir.delete(recursive: true));
      Future<PlaybackTrack> song(String name, int hz) async {
        final file = await File(p.join(dir.path, '$name.wav'))
            .writeAsBytes(silentWav(seconds: 4, sampleRate: hz, channels: 2));
        return PlaybackTrack(path: file.path, title: name);
      }

      final a = await song('first', 44100);
      final b = await song('second', 48000);
      final player = PlaybackController(_createBackend, initialVolume: 0);
      final session = PlaybackSession(player);
      try {
        player.audio.setCrossfade(enabled: true);
        player.audio.setRate(1.8);
        await session.playCollection(() async => [a, a, b], selected: a);
        await until(() => player.snapshot.position > Duration.zero);
        var reportedBuffering = false;
        player.addListener(() {
          if (player.snapshot.buffering) reportedBuffering = true;
        });
        for (final index in [2, 0, 2, 0]) {
          player.audio.setRate(1.8);
          await session.togglePlaying();
          await until(() => player.snapshot.phase == PlaybackPhase.paused);
          await player.seek(const Duration(milliseconds: 510));
          await session.togglePlaying();
          await until(() => player.snapshot.phase == PlaybackPhase.playing);
          player.audio.setRate(1);
          await session.playEntry(session.snapshot.entries[index].id);
          await until(
            () =>
                session.currentIndex == index &&
                player.snapshot.phase == PlaybackPhase.playing &&
                player.snapshot.position > const Duration(milliseconds: 500),
          );
        }
        expect(session.snapshot.failedIds, isEmpty);
        expect(player.snapshot.failure, isNull);
        expect(
          reportedBuffering,
          isFalse,
          reason:
              'Reopening the mix for a local seek must not hide the seek bar.',
        );
      } finally {
        await session.retire();
        session.dispose();
        player.dispose();
      }
    },
  );
  testWidgets(
    'paused session resumes at the saved time through the transport',
    (tester) async {
      final scratch = await _scratch('shizuku-resume-');
      addTearDown(() => scratch.delete(recursive: true));
      final catalog = p.join(scratch.path, 'catalog');
      final music = await Directory(p.join(scratch.path, 'music')).create();
      final source = await File(p.join(music.path, 'resume.wav'))
          .writeAsBytes(silentWav());
      const position = Duration(seconds: 5);
      await tester.runAsync(() async {
        final store = await SqliteLibraryGateway.open(catalog);
        final audio = PlaybackController(_createBackend, initialVolume: 0);
        final session = PlaybackSession(audio);
        final checkpoints = PlaybackRecovery(session);
        try {
          await checkpoints.connect(store);
          final imported = store.changes
              .asyncMap((_) => store.snapshot())
              .firstWhere((snapshot) => !snapshot.scanning)
              .timeout(const Duration(seconds: 15));
          await store.importFolder(music.path);
          final track = (await imported).tracks.single;
          await session.playTrack(libraryPlaybackTrack(track));
          await until(() => audio.snapshot.phase == PlaybackPhase.playing);
          await session.togglePlaying();
          await until(() => audio.snapshot.phase == PlaybackPhase.paused);
          await audio.seek(position);
        } finally {
          await checkpoints.close();
          await session.retire();
          session.dispose();
          audio.dispose();
          await store.close();
        }
      });
      final native = NativeWindowBackend.create();
      final window = WindowController(native);
      final playback = PlaybackController(
        _createBackend,
        initialVolume: 0,
        devices: desktopOutputDevices(),
      );
      final restored = LibrarySession(
        playback: playback,
        dataDirectory: catalog,
      );
      final library = restored.library;
      final session = restored.session;
      addTearDown(() async {
        await restored.retire();
        restored.dispose();
        await window.retire();
        window.dispose();
      });
      await library.initialize();
      await tester.pumpWidget(
        ShizukuApp(
          window: window,
          session: session,
          library: library,
          readSongFile: readLocalSongFile,
          explorer: openInExplorer,
          selectFolder: () async => null,
        ),
      );
      native.show();
      await tester.pumpAndSettle();
      expect(playback.snapshot.phase, PlaybackPhase.paused);
      expect(playback.snapshot.track!.path, source.path);
      expect(
        (playback.snapshot.position - position).abs(),
        lessThan(const Duration(milliseconds: 350)),
      );
      final pausedAt = playback.snapshot.position;
      await tester.tap(find.byKey(const ValueKey('settings')).hitTestable());
      await tester.pumpAndSettle();
      final fade = find.byKey(const ValueKey('crossfade-enabled'));
      await tester.ensureVisible(fade);
      await tester.pumpAndSettle();
      await tester.tap(fade);
      await tester.pumpAndSettle();
      expect(playback.audio.crossfade.enabled, isTrue);
      expect(playback.snapshot.phase, PlaybackPhase.paused);
      expect(playback.snapshot.position, pausedAt);
      final heart = find
          .byKey(const ValueKey('playback-favorite'))
          .hitTestable();
      final entry = find
          .byKey(const ValueKey('now-playing-entry'))
          .hitTestable();
      final current = playback.snapshot.track!;
      await tester.tap(find.byKey(const ValueKey('playback-rate')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('rate-slider')));
      await tester.pumpAndSettle();
      expect(playback.snapshot.rate, 1.3);
      expect(playback.snapshot.phase, PlaybackPhase.paused);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await tester.tap(heart);
      await pumpUntil(
        tester,
        () => library.snapshot.personal.liked.contains(current.id),
      );
      expect(tester.widget<IconButton>(heart).isSelected, isTrue);
      expect(find.byKey(const ValueKey('now-playing-back')), findsNothing);
      await tester.tap(entry);
      await tester.pumpAndSettle();
      expect(tester.widget<IconButton>(heart).isSelected, isTrue);
      await tester.tap(heart);
      await pumpUntil(tester, () => library.snapshot.personal.liked.isEmpty);
      expect(tester.widget<IconButton>(heart).isSelected, isFalse);
      expect(
        find.byKey(const ValueKey('now-playing-back')).hitTestable(),
        findsOneWidget,
      );
      expect(playback.snapshot.track, same(current));
      expect(playback.snapshot.phase, PlaybackPhase.paused);
      await tester.tap(find.byKey(const ValueKey('play-pause')));
      await pumpUntil(
        tester,
        () =>
            playback.snapshot.phase == PlaybackPhase.playing &&
            playback.snapshot.position >
                position + const Duration(milliseconds: 100),
      );
      expect(playback.snapshot.position, lessThan(const Duration(seconds: 8)));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('native decoding, playback, recovery and integrated navigation', (
    tester,
  ) async {
    final scratch = await _scratch('shizuku-playback-');
    final music = await Directory(p.join(scratch.path, '音楽 # % ü')).create();
    final originals = <String, List<int>>{};
    // The sandboxed app can use its own generated files. Checkout fixtures
    // are also tested outside the sandbox on macOS.
    for (final name
        in Platform.isMacOS
            ? const <String>[]
            : const [
                'tagged.mp3',
                'tagged.flac',
                'tagged.m4a',
                'tagged.opus',
                'tagged.ogg',
                'raw.aac',
              ]) {
      final source = File(p.absolute('test/fixtures/audio_metadata/$name'));
      originals[source.path] = await source.readAsBytes();
      await source.copy(
        p.join(
          music.path,
          '星 [${p.basenameWithoutExtension(name)}]${p.extension(name)}',
        ),
      );
    }
    final trackCount = originals.length + 2;
    final wave = File(p.join(music.path, 'Silent.wav'));
    final silence = silentWav();
    await wave.writeAsBytes(silence);
    final ima = File(p.join(music.path, 'Stereo IMA.wav'));
    final compressed = silentImaWave();
    await ima.writeAsBytes(compressed);
    addTearDown(() async {
      await scratch.delete(recursive: true);
    });

    await tester.runAsync(() async {
      for (final file
          in await music
              .list()
              .where((entry) => entry is File)
              .cast<File>()
              .toList()) {
        final backend = await _createBackend();
        var position = Duration.zero;
        var duration = Duration.zero;
        var completed = false;
        var playing = false;
        PlaybackFailure? failure;
        final subscription = backend.updates.listen((update) {
          position = update.position ?? position;
          duration = update.duration ?? duration;
          completed = update.completed ?? completed;
          playing = update.playing ?? playing;
          failure = update.failure ?? failure;
        });
        try {
          await backend.setVolume(0);
          await backend.open(
            PlaybackTrack(path: file.path, title: p.basename(file.path)),
          );
          await until(() => duration > Duration.zero);
          await backend.setPlaying(true);
          await until(() => playing);
          await until(() => position > const Duration(milliseconds: 200));
          expect(failure, isNull, reason: p.basename(file.path));
          await backend.setPlaying(false);
          await until(() => !playing);
          await Future<void>.delayed(const Duration(milliseconds: 150));
          final paused = position;
          await Future<void>.delayed(const Duration(milliseconds: 250));
          expect(
            (position - paused).abs(),
            lessThan(const Duration(milliseconds: 100)),
          );
          final target = Duration(milliseconds: duration.inMilliseconds ~/ 2);
          await backend.seek(target);
          await until(
            () => (position - target).abs() < const Duration(milliseconds: 350),
          );
          await backend.setPlaying(true);
          await until(() => playing);
          await until(
            () => position > target + const Duration(milliseconds: 100),
          );
          await backend.seek(duration - const Duration(milliseconds: 400));
          await until(() => completed);
          expect(failure, isNull, reason: p.basename(file.path));
        } on PlaybackBackendException catch (error, stack) {
          Error.throwWithStackTrace(
            TestFailure(
              '${p.basename(file.path)}: ${error.failure} at $position of $duration',
            ),
            stack,
          );
        } finally {
          await subscription.cancel();
          await backend.close();
        }
      }
      final invalid = await File(p.join(scratch.path, 'invalid.flac'))
          .writeAsString('not an audio stream');
      final broken = await _createBackend();
      try {
        await broken.setVolume(0);
        await expectLater(
          broken.open(PlaybackTrack(path: invalid.path, title: 'Invalid')),
          throwsA(isA<PlaybackBackendException>()),
        );
      } finally {
        await broken.close();
      }
    });
    if (tester.takeException() case final Object error) throw error;

    final native = NativeWindowBackend.create();
    final library = LibraryController(
      () => SqliteLibraryGateway.open(p.join(scratch.path, 'catalog')),
    );
    final playback = PlaybackController(_createBackend, initialVolume: 0);
    final session = PlaybackSession(playback);
    final window = WindowController(
      native,
      beforeClose: () async {
        await session.retire();
        await library.retire();
      },
    );
    addTearDown(() async {
      await session.retire();
      session.dispose();
      playback.dispose();
      await library.retire();
      library.dispose();
      await window.retire();
      window.dispose();
    });
    await library.initialize();
    await tester.pumpWidget(
      ShizukuApp(
        explorer: openInExplorer,
        readSongFile: readLocalSongFile,
        window: window,
        library: library,
        session: session,
        selectFolder: () async => music.path,
      ),
    );
    native.show();
    final nativeWindow = desktop.WindowManager.instance.getCurrent()!;
    nativeWindow.setSize(const Size(1000, 720).toNative(), false);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('import-folder')));
    await pumpUntil(
      tester,
      () =>
          !library.importing &&
          !library.snapshot.scanning &&
          library.snapshot.total == trackCount,
    );
    final recording = library.snapshot.tracks.firstWhere(
      (track) => track.path == ima.path,
    );
    expect(recording.durationMs, 4082);
    final selected = library.snapshot.tracks.firstWhere(
      (track) => track.path == wave.path,
    );
    await tester.tap(find.byKey(ValueKey('track-${selected.id}')));
    await pumpUntil(
      tester,
      () => playback.snapshot.phase == PlaybackPhase.playing,
    );
    await pumpUntil(
      tester,
      () => playback.snapshot.position > const Duration(milliseconds: 200),
    );
    expect(session.snapshot.entries, hasLength(trackCount));
    await tester.tap(find.byKey(const ValueKey('next-track')));
    await pumpUntil(
      tester,
      () =>
          playback.snapshot.track?.id != selected.id &&
          playback.snapshot.phase == PlaybackPhase.playing,
    );
    await tester.tap(find.byKey(const ValueKey('previous-track')));
    await pumpUntil(
      tester,
      () =>
          playback.snapshot.track?.id == selected.id &&
          playback.snapshot.phase == PlaybackPhase.playing,
    );
    await tester.tap(find.byKey(const ValueKey('now-playing-entry')));
    await pumpUntil(
      tester,
      () => find
          .byKey(const ValueKey('now-playing-back'))
          .hitTestable()
          .evaluate()
          .isNotEmpty,
    );
    expect(
      find.byKey(const ValueKey('now-playing-back')).hitTestable(),
      findsOneWidget,
    );
    // The back control can receive input before the outgoing bar has
    // retired. Wait for the transport to have one active owner.
    final transport = find.byKey(const ValueKey('play-pause'));
    await pumpUntil(
      tester,
      () =>
          transport.evaluate().length == 1 &&
          transport.hitTestable().evaluate().isNotEmpty &&
          tester.widget<IconButton>(transport).onPressed != null,
    );
    await tester.tap(transport);
    await pumpUntil(
      tester,
      () => playback.snapshot.phase == PlaybackPhase.paused,
    );
    await tester.tap(find.byKey(const ValueKey('playback-seek')));
    await pumpUntil(
      tester,
      () =>
          playback.snapshot.position > const Duration(seconds: 3) &&
          playback.snapshot.pendingSeek == null,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(
      find.byKey(ValueKey('track-${selected.id}')).hitTestable(),
      findsOneWidget,
    );
    expect(
      tester
          .widget<InkWell>(find.byKey(const ValueKey('now-playing-entry')))
          .focusNode
          ?.hasFocus,
      isTrue,
    );
    await tester.tap(find.byKey(const ValueKey('settings')));
    await tester.pumpAndSettle();
    expect(playback.snapshot.phase, PlaybackPhase.paused);
    await tester.tap(find.byKey(const ValueKey('library-destination')));
    await tester.pumpAndSettle();
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(
          reduceMotion: true,
          disableAnimations: true,
        );
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    nativeWindow.setSize(const Size(720, 560).toNative(), false);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('now-playing-entry')));
    await pumpUntil(
      tester,
      () => find
          .byKey(const ValueKey('now-playing-back'))
          .hitTestable()
          .evaluate()
          .isNotEmpty,
    );
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const ValueKey('now-playing-back')));
    await tester.pumpAndSettle();

    tester.platformDispatcher.clearTextScaleFactorTestValue();
    nativeWindow.setSize(const Size(1000, 720).toNative(), false);
    final missing = PlaybackTrack(
      id: 99,
      path: p.join(scratch.path, 'restored.wav'),
      title: '恢复检查',
    );
    final available = PlaybackTrack(
      id: selected.id,
      path: wave.path,
      title: selected.title,
    );
    unawaited(
      session.playCollection(
        () async => [missing, available],
        selected: missing,
      ),
    );
    await pumpUntil(
      tester,
      () =>
          playback.snapshot.track == available &&
          playback.snapshot.phase == PlaybackPhase.playing,
    );
    expect(session.snapshot.skippedCount, 1);
    await tester.tap(find.byKey(const ValueKey('open-queue')));
    await tester.pump(const Duration(milliseconds: 300));
    final retry = find.byKey(
      ValueKey('queue-retry-${session.snapshot.entries.first.id}'),
    );
    expect(retry.hitTestable(), findsOneWidget);
    await tester.runAsync(() => File(missing.path).writeAsBytes(silence));
    await tester.tap(retry);
    await pumpUntil(
      tester,
      () =>
          playback.snapshot.track == missing &&
          playback.snapshot.phase == PlaybackPhase.playing,
    );
    await tester.tap(find.byKey(const ValueKey('clear-queue')));
    await tester.pump();
    expect(session.snapshot.entries, isEmpty);
    expect(playback.snapshot.phase, PlaybackPhase.playing);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(find.byKey(const ValueKey('close-queue')), findsNothing);
    await tester.runAsync(() async {
      for (var index = 0; index < 6; index++) {
        await session.playTrack(missing);
      }
      final loading = session.playTrack(missing);
      final closing = session.retire();
      await loading;
      await closing;
      expect(playback.snapshot.phase, PlaybackPhase.closing);
      for (final entry in originals.entries) {
        expect(await File(entry.key).readAsBytes(), entry.value);
      }
      expect(await wave.readAsBytes(), silence);
      expect(await ima.readAsBytes(), compressed);
    });
    expect(tester.takeException(), isNull);
  });
}

const _mprisPlayer = 'org.mpris.MediaPlayer2.Player';

Future<String> _mpris(String method, [List<String> args = const []]) async {
  // Only address this runner, even if a desktop has other media sessions.
  final result = await Process.run('gdbus', [
    'call',
    '--session',
    '--timeout',
    '3',
    '--dest',
    'org.mpris.MediaPlayer2.Shizuku.instance$pid',
    '--object-path',
    '/org/mpris/MediaPlayer2',
    '--method',
    method,
    ...args,
  ]);
  if (result.exitCode != 0) throw StateError(result.stderr.toString());
  return result.stdout.toString();
}

Future<int> _mprisPosition() async {
  final response = await _mpris('org.freedesktop.DBus.Properties.Get', [
    _mprisPlayer,
    'Position',
  ]);
  return int.parse(RegExp(r'int64 (\d+)').firstMatch(response)!.group(1)!);
}

Future<void> until(bool Function() condition) async {
  final deadline = DateTime.now().add(const Duration(seconds: 8));
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      throw TimeoutException('Playback state did not converge');
    }
    await Future<void>.delayed(const Duration(milliseconds: 25));
  }
}

Future<void> pumpUntil(WidgetTester tester, bool Function() condition) async {
  final deadline = DateTime.now().add(const Duration(seconds: 10));
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      throw TimeoutException('Playback UI did not converge');
    }
    await tester.pump(const Duration(milliseconds: 50));
  }
  await tester.pump();
}
