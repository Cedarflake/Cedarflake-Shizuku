import 'dart:async';

import 'package:cedarflake_shizuku/app/presentation/shizuku_app.dart';
import 'package:cedarflake_shizuku/app/presentation/explorer_actions.dart';
import 'package:cedarflake_shizuku/app/window/file_explorer.dart';
import 'package:cedarflake_shizuku/app/window/window_controller.dart';
import 'package:cedarflake_shizuku/features/library/application/library_browser.dart';
import 'package:cedarflake_shizuku/features/library/application/library_controller.dart';
import 'package:cedarflake_shizuku/features/library/application/library_gateway.dart';
import 'package:cedarflake_shizuku/features/library/domain/library_snapshot.dart';
import 'package:cedarflake_shizuku/l10n/app_localizations.dart';
import 'package:cedarflake_shizuku/features/settings/application/theme_controller.dart';
import 'package:cedarflake_shizuku/features/settings/domain/app_theme_mode.dart';
import 'package:cedarflake_shizuku/features/settings/presentation/settings_page.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_navigation/material_navigation.dart' as nav;
import 'package:material_ui/material_ui.dart';

import '../support/fake_window_backend.dart';

void main() {
  testWidgets(
    'theme choices apply immediately and system mode tracks brightness',
    (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      final store = _ThemeStore();
      final theme = ThemeController(store);
      addTearDown(theme.dispose);
      await _pumpLibrary(
        tester,
        _Gateway(_library(SourceScanState.complete)),
        theme: theme,
      );
      await tester.tap(find.byKey(const ValueKey('library-folders-tab')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('settings')));
      await tester.pumpAndSettle();
      final strings = AppLocalizations.of(
        tester.element(find.byType(SettingsPage)),
      );
      Brightness brightness() =>
          Theme.of(tester.element(find.byType(SettingsPage))).brightness;
      expect(brightness(), Brightness.light);
      await _chooseTheme(tester, strings.themeDark);
      expect(brightness(), Brightness.dark);
      expect(store.saved, AppThemeMode.dark);
      await _chooseTheme(tester, strings.themeLight);
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      await tester.pumpAndSettle();
      expect(brightness(), Brightness.light);
      await _chooseTheme(tester, strings.themeSystem);
      expect(brightness(), Brightness.dark);
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      await tester.pumpAndSettle();
      expect(brightness(), Brightness.light);
      await tester.tap(find.byKey(const ValueKey('library-destination')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('source-1')).hitTestable(),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('scaled theme selector can recover a rejected save', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(720, 560);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final store = _ThemeStore()..canSave = false;
    final theme = ThemeController(store);
    addTearDown(theme.dispose);
    await _pumpLibrary(tester, _Gateway(const LibrarySnapshot()), theme: theme);
    await tester.tap(find.byKey(const ValueKey('settings')));
    await tester.pumpAndSettle();
    final strings = AppLocalizations.of(
      tester.element(find.byType(SettingsPage)),
    );
    await _chooseTheme(tester, strings.themeDark);
    expect(theme.mode, AppThemeMode.dark);
    expect(store.saved, AppThemeMode.system);
    expect(find.byType(SnackBar), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('library-destination')));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsPage), findsNothing);
    store.canSave = true;
    await tester.tap(find.widgetWithText(SnackBarAction, strings.retry));
    await tester.pumpAndSettle();
    expect(store.saved, AppThemeMode.dark);
    expect(find.byType(SnackBar), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('scaled folders tab stays separate from settings', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(720, 560);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _pumpLibrary(tester, _Gateway(_library(SourceScanState.complete)));

    expect(find.text('星の航路').hitTestable(), findsOneWidget);
    final folders = find.byKey(const ValueKey('library-folders-tab'));
    await tester.ensureVisible(folders);
    await tester.pumpAndSettle();
    await tester.tap(folders);
    await tester.pumpAndSettle();
    final source = find.byKey(const ValueKey('source-1'));
    expect(source.hitTestable(), findsOneWidget);
    expect(
      tester
          .widget<nav.NavigationRail>(find.byType(nav.NavigationRail))
          .selectedIndex,
      BrowseDestination.library.index,
    );
    expect(find.byType(TabBar), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const ValueKey('settings')));
    await tester.pumpAndSettle();
    expect(source, findsNothing);
    expect(find.byType(TabBar), findsNothing);
    expect(
      tester
          .widget<nav.NavigationRail>(find.byType(nav.NavigationRail))
          .selectedIndex,
      isNull,
    );
    final licenses = find.byKey(const ValueKey('open-source-licenses'));
    await tester.ensureVisible(licenses);
    var licensesFocused = false;
    for (var attempt = 0; attempt < 12 && !licensesFocused; attempt++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      FocusManager.instance.primaryFocus?.context?.visitAncestorElements((
        element,
      ) {
        licensesFocused = element == tester.element(licenses);
        return !licensesFocused;
      });
    }
    expect(licensesFocused, isTrue);
    final originalRow = tester.getRect(licenses);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byType(LicensePage), findsOneWidget);
    expect(find.byKey(const ValueKey('settings')), findsNothing);
    expect(
      find.byKey(const ValueKey('window-maximize')).hitTestable(),
      findsOneWidget,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(LicensePage), findsNothing);
    expect(tester.getRect(licenses), originalRow);

    tester.view.physicalSize = const Size(1100, 760);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byType(LicensePage), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(LicensePage), findsNothing);

    await tester.tap(find.byKey(const ValueKey('library-destination')));
    await tester.pumpAndSettle();
    expect(source.hitTestable(), findsOneWidget);
    expect(find.byType(TabBar), findsOneWidget);
    final songs = find.byKey(const ValueKey('library-songs-tab'));
    await tester.ensureVisible(songs);
    await tester.pumpAndSettle();
    await tester.tap(songs);
    await tester.pumpAndSettle();
    expect(source.hitTestable(), findsNothing);
    expect(find.text('星の航路').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cancelled folder picker can reopen and submit a later choice', (
    tester,
  ) async {
    final gateway = _Gateway(const LibrarySnapshot());
    final firstChoice = Completer<String?>();
    var pickerCalls = 0;
    await _pumpLibrary(
      tester,
      gateway,
      selectFolder: () async {
        pickerCalls++;
        return pickerCalls == 1 ? firstChoice.future : _sourcePath;
      },
    );

    final importButton = find.byKey(const ValueKey('import-folder'));
    await tester.tap(importButton, kind: PointerDeviceKind.mouse);
    await tester.pump();
    expect(tester.widget<FloatingActionButton>(importButton).onPressed, isNull);
    firstChoice.complete(null);
    await tester.pumpAndSettle();
    expect(gateway.importedPaths, isEmpty);
    expect(FocusManager.instance.highlightMode, FocusHighlightMode.touch);
    expect(
      tester.widget<FloatingActionButton>(importButton).focusNode?.hasFocus,
      isTrue,
    );
    expect(
      tester.widget<FloatingActionButton>(importButton).onPressed,
      isNotNull,
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(pickerCalls, 2);
    expect(FocusManager.instance.highlightMode, FocusHighlightMode.traditional);
    expect(gateway.importedPaths, [_sourcePath]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('narrow navigation closes by Escape, selection and scrim', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(720, 560);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _pumpLibrary(tester, _Gateway(_library(SourceScanState.complete)));
    final menu = find.byKey(const ValueKey('navigation-menu'));
    final rail = find.byType(nav.NavigationRail);
    final navigation = nav.NavigationRail.of(tester.element(menu));
    final strings = AppLocalizations.of(tester.element(menu));
    expect(tester.widget<IconButton>(menu).tooltip, strings.navigation);
    final trackPosition = tester.getTopLeft(find.text('星の航路'));

    await tester.tap(menu, kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(navigation.isOpen, isTrue);
    expect(tester.widget<IconButton>(menu).tooltip, strings.collapseNavigation);
    expect(navigation.isModal, isTrue);
    expect(FocusManager.instance.highlightMode, FocusHighlightMode.touch);
    expect(menu.hitTestable(), findsOneWidget);
    expect(
      tester.widget<nav.NavigationRail>(rail).selectedIndex,
      BrowseDestination.library.index,
    );
    expect(tester.getTopLeft(find.text('星の航路')), trackPosition);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.highlightMode, FocusHighlightMode.traditional);
    expect(navigation.isOpen, isFalse);
    expect(tester.widget<IconButton>(menu).tooltip, strings.navigation);
    expect(navigation.isModal, isFalse);
    expect(tester.widget<IconButton>(menu).focusNode?.hasFocus, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(navigation.isModal, isTrue);
    final favorites = find.byKey(const ValueKey('favorites-destination'));
    await tester.ensureVisible(favorites);
    await tester.pumpAndSettle();
    await tester.tap(favorites);
    await tester.pumpAndSettle();
    expect(navigation.isOpen, isFalse);
    expect(tester.widget<IconButton>(menu).focusNode?.hasFocus, isTrue);
    expect(find.text(strings.noFavoriteSongs).hitTestable(), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(navigation.isModal, isTrue);
    final settings = find.byKey(const ValueKey('settings'));
    await tester.ensureVisible(settings);
    await tester.pumpAndSettle();
    expect(settings.hitTestable(), findsOneWidget);
    await tester.tap(settings);
    await tester.pumpAndSettle();
    expect(navigation.isOpen, isFalse);
    expect(tester.widget<IconButton>(menu).tooltip, strings.navigation);
    expect(navigation.isModal, isFalse);
    expect(find.byKey(const ValueKey('open-source-licenses')), findsOneWidget);
    expect(tester.widget<IconButton>(menu).focusNode?.hasFocus, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(navigation.isModal, isTrue);
    final bounds = tester.getRect(find.byType(Scaffold).last);
    await tester.tapAt(Offset(bounds.right - 16, bounds.center.dy));
    await tester.pumpAndSettle();
    expect(navigation.isOpen, isFalse);
    expect(tester.widget<IconButton>(menu).tooltip, strings.navigation);
    expect(navigation.isModal, isFalse);
    expect(tester.widget<IconButton>(menu).focusNode?.hasFocus, isTrue);
    expect(find.byKey(const ValueKey('open-source-licenses')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('wide navigation stays inline and retires a resized overlay', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1100, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await _pumpLibrary(tester, _Gateway(_library(SourceScanState.complete)));
    final menu = find.byKey(const ValueKey('navigation-menu'));
    final rail = find.byType(nav.NavigationRail);
    final navigation = nav.NavigationRail.of(tester.element(menu));
    final strings = AppLocalizations.of(tester.element(menu));
    expect(tester.widget<IconButton>(menu).tooltip, strings.navigation);

    await tester.tap(menu, kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(rail, findsOneWidget);
    expect(navigation.isOpen, isTrue);
    expect(tester.widget<IconButton>(menu).tooltip, strings.collapseNavigation);
    expect(navigation.isModal, isFalse);
    expect(FocusManager.instance.highlightMode, FocusHighlightMode.touch);
    expect(tester.widget<IconButton>(menu).focusNode?.hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.highlightMode, FocusHighlightMode.traditional);
    expect(
      tester
          .widget<FloatingActionButton>(
            find.byKey(const ValueKey('import-folder')),
          )
          .focusNode
          ?.hasFocus,
      isTrue,
    );
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.moveTo(tester.getCenter(menu));
    await tester.pump();
    expect(FocusManager.instance.highlightMode, FocusHighlightMode.traditional);
    await mouse.removePointer();
    await tester.tap(find.byKey(const ValueKey('favorites-destination')));
    await tester.pumpAndSettle();
    expect(navigation.isOpen, isTrue);
    expect(find.text(strings.noFavoriteSongs).hitTestable(), findsOneWidget);
    await tester.tap(
      find.byKey(const ValueKey('settings')),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(tester.widget<nav.NavigationRail>(rail).selectedIndex, isNull);
    expect(navigation.isOpen, isTrue);
    expect(tester.widget<IconButton>(menu).tooltip, strings.collapseNavigation);
    expect(find.byKey(const ValueKey('open-source-licenses')), findsOneWidget);

    tester.view.physicalSize = const Size(720, 560);
    await tester.pumpAndSettle();
    expect(rail, findsOneWidget);
    expect(navigation.isOpen, isFalse);
    expect(tester.widget<IconButton>(menu).tooltip, strings.navigation);
    expect(navigation.isModal, isFalse);
    expect(tester.widget<IconButton>(menu).focusNode?.hasFocus, isTrue);
    await tester.tap(menu, kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(navigation.isOpen, isTrue);
    expect(tester.widget<IconButton>(menu).tooltip, strings.collapseNavigation);
    expect(navigation.isModal, isTrue);

    tester.view.physicalSize = const Size(1100, 760);
    await tester.pumpAndSettle();
    expect(rail, findsOneWidget);
    expect(navigation.isOpen, isFalse);
    expect(tester.widget<IconButton>(menu).tooltip, strings.navigation);
    expect(navigation.isModal, isFalse);
    expect(tester.widget<IconButton>(menu).focusNode?.hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(navigation.isOpen, isTrue);
    expect(tester.widget<IconButton>(menu).tooltip, strings.collapseNavigation);
    expect(navigation.isModal, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'the complete collection is scrollable immediately without reloading',
    (tester) async {
      final gateway = _Gateway(
        LibrarySnapshot(
          tracks: List.generate(
            201,
            (index) => TrackSummary(
              id: index,
              sourceId: 1,
              path: 'C:/Music/$index.flac',
              title: 'Track $index',
            ),
          ),
        ),
      );
      final controller = await _pumpLibrary(tester, gateway);
      expect(controller.snapshot.tracks, hasLength(201));
      final reads = gateway.reads;
      final list = find.descendant(
        of: find.byKey(const PageStorageKey('library-songs')),
        matching: find.byType(Scrollable),
      );
      final position = tester.state<ScrollableState>(list).position;
      position.jumpTo(position.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(gateway.reads, reads);
      expect(
        find.byKey(const ValueKey('track-200')).hitTestable(),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('folder menu restores focus and removes the selected source', (
    tester,
  ) async {
    final gateway = _Gateway(_library(SourceScanState.complete));
    final controller = await _pumpLibrary(tester, gateway);
    await tester.tap(find.byKey(const ValueKey('library-folders-tab')));
    await tester.pumpAndSettle();
    final menu = find.byKey(const ValueKey('source-menu-1'));
    await tester.tap(menu);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('source-rescan-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('source-issues-1')), findsNothing);
    expect(find.byKey(const ValueKey('source-remove-1')), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('source-remove-1')), findsNothing);
    final button = tester.widget<IconButton>(
      find.descendant(of: menu, matching: find.byType(IconButton)),
    );
    expect(button.focusNode?.hasFocus, isTrue);
    expect(gateway.removedSourceIds, isEmpty);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('source-remove-1')));
    await tester.pumpAndSettle();
    expect(gateway.removedSourceIds, [1]);
    expect(gateway.importedPaths, isEmpty);
    expect(controller.snapshot.sources, isEmpty);
    expect(controller.snapshot.tracks, isEmpty);
    expect(menu, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'the warning menu confirms only eligible cleanup and retries the source',
    (tester) async {
      final gateway = _CleanupGateway();
      final controller = await _pumpLibrary(tester, gateway);
      Future<void> tapKey(String key) async {
        await tester.tap(find.byKey(ValueKey(key)));
        await tester.pumpAndSettle();
      }

      await tapKey('library-folders-tab');
      await tapKey('source-problems-1');
      await tapKey('source-unplayable-1');
      final s = AppLocalizations.of(tester.element(find.byType(AlertDialog)));
      expect(find.text(s.confirmCleanUnplayable('原版专辑', 2)), findsOneWidget);
      await tester.tap(find.text(s.libraryCancel));
      await tester.pumpAndSettle();
      expect(gateway.cleared, isEmpty);
      await tapKey('source-problems-1');
      await tapKey('source-unplayable-1');
      await tester.tap(find.text(s.libraryClean));
      await tester.pumpAndSettle();
      expect(gateway.cleared, [(1, 2)]);
      expect(gateway.removedSourceIds, isEmpty);
      await tapKey('source-problems-1');
      expect(find.byKey(const ValueKey('source-unplayable-1')), findsNothing);
      await tapKey('source-retry-1');
      expect(gateway.retried, [(1, null)]);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      gateway.value = _library(SourceScanState.unavailable, hasIssues: true);
      await controller.refresh();
      await tester.pumpAndSettle();
      await tapKey('source-problems-1');
      expect(find.byKey(const ValueKey('source-issues-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('source-retry-1')), findsNothing);
      expect(find.byKey(const ValueKey('source-clean-1')), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      gateway.value = _library(SourceScanState.complete);
      await controller.refresh();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('source-problems-1')), findsNothing);
    },
  );

  testWidgets(
    'retrying a later scan issue keeps its neighbors and updates the source count',
    (tester) async {
      const count = ScanIssuePage.size + 2;
      final gateway =
          _Gateway(_library(SourceScanState.complete, hasIssues: true))
            ..issues = List.generate(
              count,
              (i) => ScanIssue(
                sourceId: 1,
                path: i == count - 1
                    ? '$_sourcePath\\${'long title ' * 7}sample-$i.wav'
                    : '$_sourcePath\\sample-$i.wav',
                kind: ScanIssueKind.metadata,
              ),
            );
      final target = gateway.issues[count - 2];
      final neighbor = gateway.issues.last;
      await _pumpLibrary(tester, gateway);
      for (final key in [
        'library-folders-tab',
        'source-problems-1',
        'source-issues-1',
      ]) {
        await tester.tap(find.byKey(ValueKey(key)));
        await tester.pumpAndSettle();
      }
      final dialog = find.byType(AlertDialog);
      final s = AppLocalizations.of(tester.element(dialog));
      expect(find.text(s.scanIssueCount(count)), findsOneWidget);
      final list = find.descendant(of: dialog, matching: find.byType(ListView));
      final position = tester
          .state<ScrollableState>(
            find.descendant(of: list, matching: find.byType(Scrollable)).first,
          )
          .position;
      position.jumpTo(position.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(position.extentAfter, closeTo(0, 0.5));
      final row = find.byKey(ValueKey(target.path));
      await tester.tap(
        find.descendant(of: row, matching: find.byTooltip(s.retry)),
      );
      await tester.pumpAndSettle();
      expect(gateway.retried, [(1, target.path)]);
      expect(find.text(s.scanIssueCount(count - 1)), findsOneWidget);
      expect(row, findsNothing);
      final nextRetry = find.descendant(
        of: find.byKey(ValueKey(neighbor.path)),
        matching: find.byTooltip(s.retry),
      );
      expect(nextRetry.hitTestable(), findsOneWidget);
      await tester.tap(nextRetry);
      await tester.pumpAndSettle();
      expect(gateway.retried.last, (1, neighbor.path));
      expect(find.text(s.scanIssueCount(count - 2)), findsOneWidget);
      await tester.tap(find.text(s.retryAllIssues));
      await tester.pumpAndSettle();
      expect(gateway.retried.last, (1, null));
      expect(find.text(s.noScanIssues), findsOneWidget);
    },
  );

  testWidgets('scan result and warning menu open the same source issues', (
    tester,
  ) async {
    final opened = <(String, bool)>[];
    const issuePath = r'C:\Music\原版专辑\unreadable.flac';
    final gateway = _Gateway(_library(SourceScanState.scanning))
      ..issues = const [
        ScanIssue(sourceId: 1, path: issuePath, kind: ScanIssueKind.inspection),
        ScanIssue(
          sourceId: 2,
          path: r'C:\Other\other.mp3',
          kind: ScanIssueKind.metadata,
        ),
      ];
    final controller = await _pumpLibrary(
      tester,
      gateway,
      settle: false,
      explorer: (path, {required select}) async {
        opened.add((path, select));
        return true;
      },
    );
    await tester.pumpAndSettle();
    gateway.value = _library(SourceScanState.complete, hasIssues: true);
    await controller.refresh();
    await tester.pumpAndSettle();
    final details = find.text('unreadable.flac');
    expect(details, findsNothing);
    await tester.tap(find.byType(SnackBarAction));
    await tester.pumpAndSettle();
    expect(details, findsOneWidget);
    expect(find.text('other.mp3'), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);

    await tester.tap(find.byKey(const ValueKey('library-folders-tab')));
    await tester.pumpAndSettle();
    expect(details, findsNothing);
    await tester.tap(find.byKey(const ValueKey('source-problems-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('source-issues-1')));
    await tester.pumpAndSettle();
    expect(details, findsOneWidget);
    expect(
      tester.widget<SelectableText>(find.byType(SelectableText)).data,
      issuePath,
    );
    await tester.tap(find.byTooltip('在资源管理器中打开'));
    await tester.pumpAndSettle();
    expect(opened, [(issuePath, true)]);
    await tester.tap(find.byTooltip('重试'));
    await tester.pumpAndSettle();
    expect(gateway.retried, [(1, issuePath)]);
    expect(gateway.issues.single.sourceId, 2);
    expect(details, findsNothing);
    await tester.tap(
      find.text(
        MaterialLocalizations.of(tester.element(find.byType(AlertDialog)))
            .closeButtonLabel,
      ),
    );
    await tester.pumpAndSettle();
    expect(details, findsNothing);
    await tester.tap(find.byKey(const ValueKey('library-songs-tab')));
    await tester.pumpAndSettle();
    expect(find.text('星の航路'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'stop stays pending until the scan retires and then permits resume',
    (tester) async {
      final gateway = _Gateway(_library(SourceScanState.scanning));
      final stopCompletion = Completer<void>();
      gateway.stopCompletion = stopCompletion;
      final controller = await _pumpLibrary(tester, gateway, settle: false);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('library-scan-notice')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('stop-scan')));
      await tester.pump();
      expect(gateway.stopCalls, 1);
      expect(controller.stopping, isTrue);
      expect(
        tester
            .widget<TextButton>(find.byKey(const ValueKey('stop-scan')))
            .onPressed,
        isNull,
      );
      expect(find.byKey(const ValueKey('library-scan-notice')), findsOneWidget);

      stopCompletion.complete();
      await tester.pumpAndSettle();
      expect(controller.stopping, isFalse);
      expect(controller.snapshot.scanning, isFalse);
      expect(find.byKey(const ValueKey('library-scan-notice')), findsNothing);
      expect(find.byKey(const ValueKey('library-scan-result')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('library-folders-tab')));
      await tester.pumpAndSettle();
      final menu = find.byKey(const ValueKey('source-menu-1'));
      await tester.ensureVisible(menu);
      await tester.tap(menu);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('source-rescan-1')));
      await tester.pumpAndSettle();
      expect(gateway.importedPaths, [_sourcePath]);
    },
  );

  testWidgets('scan notifications survive navigation and complete only once', (
    tester,
  ) async {
    final gateway = _Gateway(_library(SourceScanState.complete));
    final store = _ThemeStore()..canSave = false;
    final theme = ThemeController(store);
    addTearDown(theme.dispose);
    final controller = await _pumpLibrary(tester, gateway, theme: theme);
    expect(find.byType(SnackBar), findsNothing);
    gateway.value = _library(SourceScanState.scanning);
    await controller.refresh();
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('library-scan-notice')).hitTestable(),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('settings')));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsPage), findsOneWidget);
    expect(
      find.byKey(const ValueKey('stop-scan')).hitTestable(),
      findsOneWidget,
    );
    final strings = AppLocalizations.of(
      tester.element(find.byType(SettingsPage)),
    );
    await _chooseTheme(tester, strings.themeLight);
    expect(
      find.widgetWithText(SnackBarAction, strings.retry).hitTestable(),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('library-scan-notice')), findsNothing);
    store.canSave = true;
    await tester.tap(find.widgetWithText(SnackBarAction, strings.retry));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('stop-scan')).hitTestable(),
      findsOneWidget,
    );
    tester.view.physicalSize = const Size(720, 560);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('stop-scan')).hitTestable(),
      findsOneWidget,
    );
    gateway.value = _library(SourceScanState.complete);
    await controller.refresh();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('library-scan-notice')), findsNothing);
    expect(find.byKey(const ValueKey('library-scan-result')), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await controller.refresh();
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'an immediately unavailable source does not announce scan completion',
    (tester) async {
      final gateway = _Gateway(_library(SourceScanState.complete));
      gateway.onImport = () =>
          gateway.value = _library(SourceScanState.unavailable);
      final controller = await _pumpLibrary(tester, gateway);
      await controller.importFolder(_sourcePath);
      await tester.pumpAndSettle();
      final notice = find.byKey(const ValueKey('library-scan-result'));
      final strings = AppLocalizations.of(tester.element(notice));
      expect(
        find.descendant(
          of: notice,
          matching: find.text(strings.sourceUnavailable),
        ),
        findsOneWidget,
      );
      expect(find.text(strings.scanComplete), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}

const _sourcePath = r'C:\Music\原版专辑';

LibrarySnapshot _library(SourceScanState state, {bool hasIssues = false}) =>
    LibrarySnapshot(
      sources: [
        SourceSummary(
          id: 1,
          path: _sourcePath,
          state: state,
          visited: 12,
          hasIssues: hasIssues,
        ),
      ],
      tracks: const [
        TrackSummary(
          id: 2,
          sourceId: 1,
          path: r'C:\Music\原版专辑\星の航路.flac',
          title: '星の航路',
          artist: 'Original Artist',
          album: 'Original Album',
          durationMs: 125000,
        ),
      ],
    );

Future<LibraryController> _pumpLibrary(
  WidgetTester tester,
  _Gateway gateway, {
  Future<String?> Function()? selectFolder,
  OpenInExplorer explorer = openInExplorer,
  bool settle = true,
  ThemeController? theme,
}) async {
  final controller = LibraryController(() async => gateway);
  final window = WindowController(FakeWindowBackend());
  addTearDown(() async {
    await controller.retire();
    controller.dispose();
    await window.retire();
    window.dispose();
  });
  await controller.initialize();
  await tester.pumpWidget(
    ShizukuApp(
      window: window,
      theme: theme,
      explorer: explorer,
      readSongFile: (_) async => null,
      library: controller,
      nativeRegions: false,
      selectFolder: selectFolder ?? () async => null,
    ),
  );
  if (settle) await tester.pumpAndSettle();
  return controller;
}

class _CleanupGateway extends _Gateway implements SynchronizedLibraryGateway {
  _CleanupGateway()
    : super(
        const LibrarySnapshot(
          sources: [
            SourceSummary(
              id: 1,
              path: _sourcePath,
              state: SourceScanState.complete,
              hasIssues: true,
              unplayableCount: 2,
            ),
          ],
        ),
      ) {
    issues = const [
      ScanIssue(
        sourceId: 1,
        path: r'C:\Music\tag.wav',
        kind: ScanIssueKind.metadata,
      ),
    ];
  }

  final cleared = <(int, int)>[];
  @override
  Future<void> startSynchronization() async {}
  @override
  Future<void> relocateSource(int sourceId, String path) async =>
      fail('Unexpected relocation');
  @override
  Future<void> cleanMissing(int sourceId, {int? expectedCount}) async =>
      fail('Unexpected missing cleanup');
  @override
  Future<int> cleanUnplayable(
    SourceSummary source, {
    required int expectedCount,
  }) async {
    cleared.add((source.id, expectedCount));
    value = _library(SourceScanState.complete, hasIssues: true);
    return expectedCount;
  }
}

class _Gateway implements LibraryGateway {
  @override
  Future<int?> reviewIssues() async => null;
  @override
  Future<void> retryTrack(int id) async {}
  @override
  Future<int> retryScanIssues(SourceSummary source, {String? path}) async {
    retried.add((source.id, path));
    issues = issues
        .where(
          (i) => i.sourceId != source.id || (path != null && i.path != path),
        )
        .toList();
    return 0;
  }

  final retried = <(int, String?)>[];

  _Gateway(this.value);
  LibrarySnapshot value;
  int reads = 0;
  List<ScanIssue> issues = const [];
  @override
  Future<ScanIssuePage> scanIssues(int sourceId, {int page = 0}) async {
    final rows = issues.where((issue) => issue.sourceId == sourceId).toList();
    if (rows.isEmpty) return const ScanIssuePage.empty();
    final number = page.clamp(0, (rows.length - 1) ~/ ScanIssuePage.size);
    return ScanIssuePage(
      number: number,
      total: rows.length,
      items: rows
          .skip(number * ScanIssuePage.size)
          .take(ScanIssuePage.size)
          .toList(),
    );
  }

  final _changes = StreamController<void>.broadcast();
  final importedPaths = <String>[];
  final removedSourceIds = <int>[];
  Completer<void>? stopCompletion;
  int stopCalls = 0;
  void Function()? onImport;

  @override
  Stream<void> get changes => _changes.stream;
  @override
  Future<LibrarySnapshot> snapshot() async {
    reads++;
    return value;
  }

  @override
  Future<void> importFolder(String path) async {
    importedPaths.add(path);
    onImport?.call();
  }

  @override
  Future<void> removeSource(int sourceId) async {
    removedSourceIds.add(sourceId);
    final tracks = value.tracks
        .where((track) => track.sourceId != sourceId)
        .toList();
    value = LibrarySnapshot(
      sources: value.sources.where((source) => source.id != sourceId).toList(),
      tracks: tracks,
    );
    _changes.add(null);
  }

  @override
  Future<void> stop() async {
    stopCalls++;
    await stopCompletion?.future;
    value = _library(SourceScanState.stopped);
    _changes.add(null);
  }

  @override
  Future<void> close() => _changes.close();
}

Future<void> _chooseTheme(WidgetTester tester, String label) async {
  final menu = find.byKey(const ValueKey('theme-mode'));
  await tester.ensureVisible(menu);
  await tester.tap(menu);
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).hitTestable().last);
  await tester.pumpAndSettle();
}

class _ThemeStore implements ThemePreferenceStore {
  AppThemeMode saved = AppThemeMode.system;
  bool canSave = true;

  @override
  AppThemeMode load() => saved;

  @override
  bool save(AppThemeMode mode) {
    if (!canSave) return false;
    saved = mode;
    return true;
  }
}
