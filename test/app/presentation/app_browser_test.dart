import 'package:cedarflake_shizuku/features/library/application/browsing/library_browser.dart';
import 'package:cedarflake_shizuku/features/library/domain/library_browse.dart';
import 'package:cedarflake_shizuku/features/library/domain/library_snapshot.dart';
import 'package:cedarflake_shizuku/l10n/app_localizations.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_navigation/material_navigation.dart' as nav;
import 'package:material_ui/material_ui.dart';

import '../../support/browser_fixture.dart';
import '../../support/desktop_semantics_binding.dart';

void main() {
  DesktopSemanticsBinding();

  testWidgets('scaled folders tab stays separate from settings', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(720, 560);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpLibrary(
      tester,
      BrowserGateway(browserSnapshot(SourceScanState.complete)),
    );

    expect(find.text('星の航路').hitTestable(), findsOneWidget);
    final folders = find.byKey(const ValueKey('library-folders-tab'));
    for (final section in LibrarySection.values) {
      final tab = find.byKey(ValueKey('library-${section.name}-tab'));
      expect(tab.hitTestable(), findsOneWidget);
      expect(
        tester.getRect(tab).right,
        lessThanOrEqualTo(tester.getRect(find.byType(TabBar)).right),
      );
    }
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

  testWidgets('interrupted rail selection settles when motion is reduced', (
    tester,
  ) async {
    await pumpLibrary(
      tester,
      BrowserGateway(browserSnapshot(SourceScanState.complete)),
    );
    final items = find.byType(nav.NavigationDestination);
    Iterable<nav.NavigationDestination> destinations() =>
        tester.widgetList<nav.NavigationDestination>(items);
    Future<void> select(BrowseDestination target) async {
      await tester.tap(find.byKey(ValueKey('${target.name}-destination')));
      await tester.pump();
    }

    final title = find.text('星の航路');
    final accessibleTitle = find.semantics.byLabel(RegExp('星の航路'));
    expect(accessibleTitle, findsOneWidget);
    await select(BrowseDestination.home);
    await tester.pump(const Duration(milliseconds: 48));
    // The outgoing page still paints, but cannot act on a screen-reader command.
    expect(title, findsOneWidget);
    expect(title.hitTestable(), findsNothing);
    expect(accessibleTitle, findsNothing);
    final home = destinations().singleWhere((item) => item.selected);
    expect(home.destinationAnimation.isAnimating, isTrue);
    await select(BrowseDestination.favorites);
    await tester.pump(const Duration(milliseconds: 16));
    expect(home.destinationAnimation.status, AnimationStatus.reverse);

    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(reduceMotion: true);
    await tester.pump();
    void expectSettled(BrowseDestination target) {
      final selected = destinations().singleWhere((item) => item.selected);
      expect(selected.icon.key, ValueKey('${target.name}-destination'));
      for (final item in destinations()) {
        expect(item.destinationAnimation.value, item.selected ? 1 : 0);
      }
    }

    expectSettled(BrowseDestination.favorites);
    await select(BrowseDestination.library);
    expectSettled(BrowseDestination.library);
    await tester.pumpAndSettle();
    expect(title.hitTestable(), findsOneWidget);
    expect(accessibleTitle, findsOneWidget);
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
    await pumpLibrary(
      tester,
      BrowserGateway(browserSnapshot(SourceScanState.complete)),
    );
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
    await pumpLibrary(
      tester,
      BrowserGateway(browserSnapshot(SourceScanState.complete)),
    );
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
}
