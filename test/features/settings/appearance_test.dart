import 'dart:io';

import 'package:cedarflake_shizuku/app/presentation/shizuku_theme.dart';
import 'package:cedarflake_shizuku/features/playback/presentation/playback_lyrics.dart';
import 'package:cedarflake_shizuku/features/settings/adapters/native_appearance_preference_store.dart';
import 'package:cedarflake_shizuku/features/settings/application/appearance_controller.dart';
import 'package:cedarflake_shizuku/features/settings/domain/appearance_preferences.dart';
import 'package:cedarflake_shizuku/features/settings/presentation/appearance_scope.dart';
import 'package:cedarflake_shizuku/features/settings/presentation/settings_page.dart';
import 'package:cedarflake_shizuku/l10n/app_localizations.dart';
import 'package:flutter/services.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nativeapi/nativeapi.dart' show Preferences;

void main() {
  test('native appearance settings survive reopening alongside the theme', () {
    final scope =
        'Cedarflake.Shizuku.Tests.Appearance.$pid.${DateTime.now().microsecondsSinceEpoch}';
    final preferences = Preferences.createWithScope(scope);
    if (preferences == null) fail('Could not open the test preferences.');
    addTearDown(() {
      try {
        expect(preferences.clear(), isTrue);
      } finally {
        preferences.dispose();
      }
    });
    expect(preferences.set('themeMode', 'dark'), isTrue);
    final store = NativeAppearancePreferenceStore(scope: scope);
    expect(
      store.save((
        font: InterfaceFont.yahei,
        coverColor: false,
        lyrics: const LyricStyle(
          font: LyricFont.simsun,
          size: 40,
          weight: 800,
          spacingTenths: 24,
          alignment: LyricAlignment.center,
        ),
      )),
      isTrue,
    );
    final restored = NativeAppearancePreferenceStore(scope: scope).load();
    expect(restored.font, InterfaceFont.yahei);
    expect(restored.coverColor, isFalse);
    expect(restored.lyrics.font, LyricFont.simsun);
    expect(restored.lyrics.size, 40);
    expect(restored.lyrics.weight, 800);
    expect(restored.lyrics.spacingTenths, 24);
    expect(restored.lyrics.alignment, LyricAlignment.center);
    expect(preferences.get('themeMode', ''), 'dark');
  }, skip: !Platform.isWindows);

  test('unsafe slider inputs default individually without discarding the remaining choices', () {
    final store = _Store()
      ..encoded =
          '{"font":"dengxian","coverColor":false,"lyricFont":"kaiti",'
          '"size":0,"weight":450,"spacingTenths":99,"alignment":"right"}';
    final appearance = AppearanceController(store);
    addTearDown(appearance.dispose);
    final restored = appearance.lyrics;
    expect(restored.size, defaultAppearance.lyrics.size);
    expect(restored.weight, defaultAppearance.lyrics.weight);
    expect(restored.spacingTenths, defaultAppearance.lyrics.spacingTenths);
    expect(restored.font, LyricFont.kaiti);
    expect(restored.alignment, LyricAlignment.right);

    store.acceptWrites = false;
    expect(appearance.setLyrics(restored.copyWith(size: 38)), isFalse);
    expect(appearance.lyrics.size, 38);
    store.acceptWrites = true;
    expect(appearance.save(), isTrue);
    final reopened = AppearanceController(store);
    addTearDown(reopened.dispose);
    expect(reopened.coverColor, isFalse);
    expect(reopened.font, InterfaceFont.dengxian);
    expect(reopened.lyrics.size, 38);
    expect(reopened.lyrics.alignment, LyricAlignment.right);
  });

  testWidgets(
    'editing a wrapped lyric preserves its timeline and resetting in settings leaves the app preferences intact',
    (tester) async {
      final store = _Store();
      final appearance = AppearanceController(store)
        ..setFont(InterfaceFont.yahei)
        ..setCoverColor(false);
      addTearDown(appearance.dispose);
      Widget host(Widget child) => AppearanceScope(
        notifier: appearance,
        child: MaterialApp(
          locale: const Locale('zh'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          theme: shizukuTheme(Brightness.light),
          home: Scaffold(body: child),
        ),
      );
      final seeks = <Duration>[];
      final offsets = <Duration>[];
      await tester.pumpWidget(
        host(
          Center(
            child: SizedBox(
              width: 380,
              height: 460,
              child: PlaybackLyrics(
                trackKey: 'long',
                text: '[00:00.00]First\n[00:04.00]A long line of text that wraps naturally in a narrow column\n[00:10.00]Last',
                position: const Duration(seconds: 5),
                playing: false,
                canSeek: true,
                pendingSeek: null,
                offset: const Duration(milliseconds: 200),
                lineAnchorY: 188,
                onSeek: seeks.add,
                onPlayFrom: seeks.add,
                onOffsetChanged: offsets.add,
                onRetry: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final view = find.byType(LyricView);
      final original = tester.widget<LyricView>(view);
      final offsetFocus = tester
          .widget<TextButton>(find.byKey(const ValueKey('lyrics-offset')))
          .focusNode!;
      offsetFocus.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      final strings = AppLocalizations.of(tester.element(find.byType(Dialog)));
      expect(find.byType(Slider), findsNothing);
      await tester.tap(find.byKey(const ValueKey('lyrics-earlier')));
      await tester.pumpAndSettle();
      expect(offsets.single, const Duration(milliseconds: 300));
      await tester.tap(find.text(strings.done));
      await tester.pumpAndSettle();
      expect(offsetFocus.hasFocus, isTrue);
      await tester.tap(find.byKey(const ValueKey('lyrics-style')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('lyrics-earlier')), findsNothing);
      final preview = find.descendant(of: find.byType(Dialog), matching: view);
      final displayed = tester.widget<LyricView>(preview);
      expect(displayed.controller, same(original.controller));
      expect(displayed.preset!.interactive, isFalse);
      expect(
        displayed.preset!.activeTextStyle.fontSize,
        original.preset!.activeTextStyle.fontSize,
      );
      expect(displayed.preset!.lineSpacing, original.preset!.lineSpacing);
      final slider = find.byType(Slider).first;
      await tester.drag(slider, const Offset(80, 0));
      await tester.pumpAndSettle();
      expect(
        appearance.lyrics.size,
        greaterThan(defaultAppearance.lyrics.size),
      );
      await tester.tap(find.byTooltip(strings.r7AlignCenter));
      await tester.pumpAndSettle();
      final previewStyle = tester.widget<LyricView>(preview).preset!;
      await tester.tap(find.text(strings.done));
      await tester.pumpAndSettle();
      final updated = tester.widget<LyricView>(view);
      expect(updated.controller, same(original.controller));
      expect(updated.controller.activeLineIndex, 1);
      expect(updated.preset!.textAlign, TextAlign.center);
      expect(previewStyle.activeTextStyle, updated.preset!.activeTextStyle);
      expect(previewStyle.textStyle, updated.preset!.textStyle);
      expect(previewStyle.textAlign, updated.preset!.textAlign);
      expect(updated.controller.attachedViewIds, hasLength(1));
      expect(offsets, [const Duration(milliseconds: 300)]);
      final bounds = tester.getRect(view);
      await tester.tapAt(
        Offset(
          bounds.left + 120,
          bounds.top + updated.preset!.activeAnchor.resolve(bounds.height),
        ),
      );
      await tester.pumpAndSettle();
      expect(seeks, [const Duration(milliseconds: 3800)]);

      await tester.pumpWidget(host(const SettingsPage()));
      await tester.pumpAndSettle();
      await tester.tap(find.text(strings.r7LyricStyle));
      await tester.pumpAndSettle();
      final example = tester.widget<LyricView>(view);
      expect(example.controller.activeLine?.text, strings.r7PreviewActive);
      await tester.tap(find.text(strings.r7ResetLyricStyle));
      await tester.pumpAndSettle();
      await tester.tap(find.text(strings.done));
      await tester.pumpAndSettle();
      final reopened = AppearanceController(store);
      addTearDown(reopened.dispose);
      expect(reopened.lyrics.size, defaultAppearance.lyrics.size);
      expect(reopened.lyrics.alignment, defaultAppearance.lyrics.alignment);
      expect(reopened.font, InterfaceFont.yahei);
      expect(reopened.coverColor, isFalse);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}

class _Store implements AppearancePreferenceStore {
  String encoded = '';
  bool acceptWrites = true;

  @override
  AppearancePreferences load() =>
      NativeAppearancePreferenceStore.decode(encoded);

  @override
  bool save(AppearancePreferences preferences) {
    if (!acceptWrites) return false;
    encoded = NativeAppearancePreferenceStore.encode(preferences);
    return true;
  }
}
