import 'dart:io';

import 'package:cedarflake_shizuku/app/desktop/desktop_settings.dart';
import 'package:cedarflake_shizuku/app/desktop/native_desktop_settings.dart';
import 'package:cedarflake_shizuku/app/desktop/desktop_tray.dart';
import 'package:cedarflake_shizuku/app/desktop/desktop_taskbar.dart';
import 'package:cedarflake_shizuku/app/presentation/close_prompt.dart';
import 'package:cedarflake_shizuku/app/presentation/desktop_settings_section.dart';
import 'package:cedarflake_shizuku/app/presentation/interface_locale.dart';
import 'package:cedarflake_shizuku/app/presentation/shizuku_app.dart';
import 'package:cedarflake_shizuku/app/window/native_window_backend.dart';
import 'package:cedarflake_shizuku/app/window/player_window.dart';
import 'package:cedarflake_shizuku/app/window/window_controller.dart';
import 'package:cedarflake_shizuku/features/library/adapters/catalog/sqlite_library_gateway.dart';
import 'package:cedarflake_shizuku/features/library/application/library_controller.dart';
import 'package:cedarflake_shizuku/features/playback/adapters/files/local_listening_details_reader.dart';
import 'package:cedarflake_shizuku/features/playback/adapters/preferences/native_lyric_offset_store.dart';
import 'package:cedarflake_shizuku/features/playback/adapters/desktop/desktop_system_media.dart';
import 'package:cedarflake_shizuku/features/playback/application/listening/listening_controller.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_controller.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_session.dart';
import 'package:cedarflake_shizuku/features/playback/application/system_media_binding.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_state.dart';
import 'package:cedarflake_shizuku/features/settings/application/appearance_controller.dart';
import 'package:cedarflake_shizuku/features/settings/presentation/appearance_scope.dart';
import 'package:cedarflake_shizuku/l10n/app_localizations.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nativeapi/nativeapi.dart' as native;
import 'package:window_manager/window_manager.dart' as desktop;

import '../test/features/settings/support/appearance_store.dart';
import '../test/support/fake_playback_backend.dart';
import '../test/support/silent_wav.dart';
import 'support/window_waits.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('paused desktop session survives tray and window form changes', (
    tester,
  ) async {
    final scratch = await Directory.systemTemp.createTemp('shizuku-desktop-');
    final library = LibraryController(
      () => SqliteLibraryGateway.open(scratch.path),
    );
    final backend = NativeWindowBackend.create();
    final form = PlayerWindow(backend);
    final prompt = ClosePrompt();
    final invoked = <DesktopCommand>[];
    final settings = DesktopSettings(null, NativeShortcuts(), invoked.add);
    var opened = 0;
    final player = PlaybackController(() async {
      opened++;
      return FakePlaybackBackend();
    });
    final session = PlaybackSession(player);
    final listening = ListeningController(
      player,
      const LocalListeningDetailsReader(),
      const NativeLyricOffsetStore(),
    );
    final media = SystemMediaBinding(session, listening, DesktopSystemMedia());
    final appearance = AppearanceController(MemoryAppearanceStore());
    final locale = InterfaceLocale(appearance);
    final tray = DesktopTray(
      session,
      listening,
      locale,
      show: () => backend.show(restoreMinimized: true),
      exit: () {},
    );
    final controller = WindowController(
      backend,
      shouldExit: () => prompt.shouldExit(
        settings,
        trayAvailable: tray.available,
        hide: backend.hide,
      ),
    );
    addTearDown(() async {
      backend.show(restoreMinimized: true);
      form.restore();
      tray.dispose();
      locale.dispose();
      appearance.dispose();
      settings.dispose();
      await media.retire();
      await listening.retire();
      listening.dispose();
      await session.retire();
      session.dispose();
      player.dispose();
      await library.retire();
      library.dispose();
      form.dispose();
      await controller.retire();
      controller.dispose();
      await scratch.delete(recursive: true);
    });

    await library.initialize();
    await tester.pumpWidget(
      PlayerWindowScope(
        notifier: form,
        nativeWindow: backend.nativeWindow,
        child: AppearanceScope(
          notifier: appearance,
          child: DesktopSettingsScope(
            notifier: settings,
            child: ShizukuApp(
              navigatorKey: prompt.navigator,
              locale: locale,
              window: controller,
              library: library,
              selectFolder: () async => null,
              explorer: (_, {required select}) async => false,
              readSongFile: (_) async => null,
              session: session,
              listening: listening,
            ),
          ),
        ),
      ),
    );
    backend.show();
    await tester.pumpAndSettle();
    final settingsButton = find.byKey(const ValueKey('settings'));
    AppLocalizations labels() =>
        AppLocalizations.of(tester.element(settingsButton));
    var strings = labels();
    final window = desktop.WindowManager.instance.getCurrent()!;
    expect(tray.available, isTrue);
    final preview = DesktopTaskbar(
      backend.nativeWindow,
      session,
      listening,
      library,
      locale,
    );
    addTearDown(preview.dispose);
    final taskbar = window.taskbar!;
    addTearDown(taskbar.dispose);
    const toolbar = MethodChannel('cedarflake_shizuku/taskbar');
    Future<List<(int, String, bool)>> submitted() async {
      final rows = await toolbar.invokeListMethod<Object?>(
        'debugSubmittedButtons',
      );
      return [
        for (final row in rows!)
          if (row case [final int id, final String label, final bool enabled])
            (id, label, enabled),
      ];
    }

    expect(await submitted(), isEmpty);
    const chord = 'Ctrl+Alt+Shift+F9';
    expect(settings.assign(DesktopCommand.toggleWindow, chord), isNull);
    final manager = native.ShortcutManager.instance;
    final handle = manager.getWithAccelerator(chord)!;
    manager.emitShortcutActivated(handle.id, chord);
    handle.dispose();
    await waitForWindow(tester, () => invoked.isNotEmpty);
    expect(invoked, [DesktopCommand.toggleWindow]);
    expect(settings.clear(), isTrue);
    expect(manager.getWithAccelerator(chord), isNull);

    player.restorePaused(
      PlaybackTrack(
        path: '${scratch.path}/absent.wav',
        title: 'Restored',
        artist: 'Desktop',
        album: 'Collection',
      ),
      const Duration(seconds: 12),
      const Duration(minutes: 3),
    );
    await tester.pumpAndSettle();
    const channel = MethodChannel('mpv_audio_kit/media_session');
    Future<Map<String, Object?>> system() async => (await channel
        .invokeMapMethod<String, Object?>('debugMediaSessionState'))!;
    final state = await system();
    expect(state['smtcEnabled'], isTrue);
    expect(state['smtcStatus'], 'paused');
    expect(state['smtcTitle'], 'Restored');
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while ((await submitted()).isEmpty && DateTime.now().isBefore(deadline)) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    final controls = await submitted();
    expect(controls, [
      (0, strings.previousTrack, false),
      (1, strings.play, true),
      (2, strings.nextTrack, false),
      (3, strings.likeSong, true),
    ]);
    expect(window.title, contains('Restored'));
    double? artworkWidth() {
      final art = taskbar.thumbnail;
      try {
        return art?.size.width.toDouble();
      } finally {
        art?.dispose();
      }
    }

    final placeholder = artworkWidth();
    expect(placeholder, isNotNull);
    expect(state['smtcArtist'], 'Desktop');
    await tester.tap(find.byKey(const ValueKey('window-close')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(strings.closeToTray));
    await tester.pump(const Duration(milliseconds: 450));
    expect(window.isVisible, isFalse);
    backend.show(restoreMinimized: true);
    await tester.pumpAndSettle();
    expect(window.isVisible, isTrue);
    expect(await submitted(), controls);
    final normal = window.size.toSize();
    await tester.tap(settingsButton);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('settings-appearance')));
    await tester.pumpAndSettle();
    final language = find.byKey(const ValueKey('app-language'));
    final target = strings.localeName == 'ja'
        ? strings.languageEnglish
        : strings.languageJapanese;
    await tester.ensureVisible(language);
    await tester.pumpAndSettle();
    await tester.tap(language);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(MenuItemButton, target));
    await tester.pumpAndSettle();
    expect(labels().localeName, isNot(strings.localeName));
    strings = labels();
    expect((await submitted()).map((button) => button.$2), [
      strings.previousTrack,
      strings.play,
      strings.nextTrack,
      strings.likeSong,
    ]);
    final nativeText = tray.nativeText;
    expect(nativeText.tooltip, contains(strings.trayPaused));
    expect(nativeText.labels, [
      strings.trayOpen,
      strings.previousTrack,
      strings.play,
      strings.nextTrack,
      strings.trayExit,
    ]);
    await tester.tap(find.byKey(const ValueKey('settings-window')));
    await tester.pumpAndSettle();
    final shortcuts = find.byKey(const ValueKey('open-shortcuts'));
    await tester.ensureVisible(shortcuts);
    await tester.pumpAndSettle();
    final shortcutRow = tester.getRect(shortcuts);
    await tester.tap(shortcuts);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('bind-previous')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await waitForWindow(tester, () => shortcuts.evaluate().isNotEmpty);
    await tester.pumpAndSettle();
    expect(shortcuts.hitTestable(), findsOneWidget);
    expect(tester.getRect(shortcuts), shortcutRow);
    await tester.tap(find.byKey(const ValueKey('now-playing-entry')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('mini-player')));
    await waitForWindow(tester, () => window.size.toSize().width < 630);
    await tester.pumpAndSettle();
    window.setSize(const Size(320, 162).toNative(), false);
    await waitForWindow(tester, () => window.size.toSize().width < 330);
    final mini = window.size.toSize();
    final request = controller.requestClose();
    await tester.pumpAndSettle();
    expect(find.text(strings.closeToTray).hitTestable(), findsOneWidget);
    expect(find.text(strings.trayExit).hitTestable(), findsOneWidget);
    await tester.tap(find.text(strings.rememberClose));
    await tester.tap(find.text(strings.libraryCancel));
    await waitForWindow(tester, () => !controller.isClosing);
    await tester.pumpAndSettle();
    await request;
    expect(settings.close, CloseAction.ask);
    final second = controller.requestClose();
    await tester.pumpAndSettle();
    expect(find.text(strings.libraryCancel).hitTestable(), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await waitForWindow(tester, () => !controller.isClosing);
    await tester.pumpAndSettle();
    await second;
    expect(form.mini, isTrue);
    expect(window.size.toSize(), mini);
    expect(window.isVisible, isTrue);
    form.togglePin();
    expect(window.isAlwaysOnTop, isTrue);
    form.restore();
    await tester.pumpAndSettle();
    expect(window.isAlwaysOnTop, isFalse);
    expect(window.size.toSize().width, closeTo(normal.width, 2));
    await tester.tap(find.byKey(const ValueKey('fullscreen-player')));
    await waitForWindow(tester, () => window.isFullScreen);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await waitForWindow(tester, () => !window.isFullScreen);
    await tester.pumpAndSettle();
    controller.toggleMaximized();
    await waitForWindow(tester, () => window.isMaximized);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('mini-player')));
    await tester.pumpAndSettle();
    expect(window.size.toSize().width, closeTo(mini.width, 2));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await waitForWindow(tester, () => !form.mini);
    await waitForWindow(tester, () => window.isMaximized);
    await tester.pumpAndSettle();
    controller.toggleMaximized();
    await waitForWindow(tester, () => !window.isMaximized);
    expect(window.size.toSize().width, closeTo(normal.width, 2));
    expect(player.snapshot.position, const Duration(seconds: 12));
    expect(player.snapshot.phase, PlaybackPhase.paused);
    expect(opened, 0);

    // A seek on a restored session only changes the SMTC timeline.
    final beforeSeek = await system();
    expect(beforeSeek['smtcControlUpdates'], greaterThan(0));
    await player.seek(const Duration(seconds: 17));
    await tester.pumpAndSettle();
    final afterSeek = await system();
    expect(afterSeek['positionMs'], 17000);
    expect(
      afterSeek['publishCount'],
      greaterThan(beforeSeek['publishCount'] as int),
    );
    expect(afterSeek['smtcControlUpdates'], beforeSeek['smtcControlUpdates']);

    // Enter through the window's WM_COMMAND handler so the runner supplies
    // the currently published revision, exactly as it does for Explorer.
    Future<void> click(int index) =>
        toolbar.invokeMethod<void>('debugClickButton', controls[index].$1);

    final cover = await rootBundle.load('assets/branding/shizuku.png');
    final artwork = await File('${scratch.path}/cover.png').writeAsBytes(
      cover.buffer.asUint8List(cover.offsetInBytes, cover.lengthInBytes),
    );
    final first = PlaybackTrack(path: '${scratch.path}/one.wav', title: 'One');
    final next = PlaybackTrack(
      path: '${scratch.path}/two.wav',
      title: 'Two',
      artworkPath: artwork.path,
    );
    await File(first.path).writeAsBytes(shortWav());
    await File(next.path).writeAsBytes(shortWav());
    await session.playCollection(() async => [first, next], selected: first);
    await click(2);
    await waitForWindow(tester, () => session.currentIndex == 1);
    await waitForWindow(tester, () {
      final width = artworkWidth();
      return width != null && width > 0 && width != placeholder;
    });
    expect((await submitted())[1].$2, strings.pause);
    await click(1);
    await waitForWindow(
      tester,
      () => player.snapshot.phase == PlaybackPhase.paused,
    );
    expect((await submitted())[1].$2, strings.play);
    await click(1);
    await waitForWindow(
      tester,
      () => player.snapshot.phase == PlaybackPhase.playing,
    );
    await click(3);
    await waitForWindow(
      tester,
      () => library.snapshot.personal.liked.isNotEmpty,
    );
    expect((await submitted())[3].$2, strings.unlikeSong);
    expect(library.snapshot.personal.liked, hasLength(1));
    await click(3);
    await waitForWindow(tester, () => library.snapshot.personal.liked.isEmpty);
    await click(0);
    await waitForWindow(
      tester,
      () =>
          session.currentIndex == 0 &&
          player.snapshot.phase == PlaybackPhase.playing,
    );
    expect(session.currentIndex, 0);
    expect(artworkWidth(), placeholder);
    expect((await submitted())[3].$2, strings.likeSong);
    expect(tester.takeException(), isNull);
    await media.retire();
    expect((await system())['smtcEnabled'], isNot(true));
    preview.dispose();
    expect(await submitted(), isEmpty);
    tray.dispose();
    expect(tray.available, isFalse);
  });
}
