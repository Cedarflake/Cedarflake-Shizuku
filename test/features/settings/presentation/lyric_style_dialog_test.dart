import 'package:cedarflake_shizuku/app/presentation/shizuku_theme.dart';
import 'package:cedarflake_shizuku/features/playback/presentation/widgets/playback_lyrics.dart';
import 'package:cedarflake_shizuku/features/settings/application/appearance_controller.dart';
import 'package:cedarflake_shizuku/features/settings/domain/appearance_preferences.dart';
import 'package:cedarflake_shizuku/features/settings/presentation/appearance_scope.dart';
import 'package:cedarflake_shizuku/features/settings/presentation/settings_page.dart';
import 'package:cedarflake_shizuku/l10n/app_localizations.dart';
import 'package:flutter/services.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/desktop_semantics_binding.dart';
import '../support/appearance_store.dart';

void main() {
  DesktopSemanticsBinding();

  testWidgets(
    'editing a wrapped lyric preserves its timeline and resetting in settings leaves the app preferences intact',
    (tester) async {
      final store = MemoryAppearanceStore();
      final appearance = AppearanceController(store)
        ..setFont(InterfaceFont.yahei)
        ..setCoverColor(false);
      addTearDown(appearance.dispose);
      Widget host(Widget child, {Locale locale = const Locale('zh')}) =>
          AppearanceScope(
            notifier: appearance,
            child: MaterialApp(
              locale: locale,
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
      await tester.pumpWidget(
        host(const SettingsPage(), locale: const Locale('ja')),
      );
      await tester.pumpAndSettle();
      final japanese = AppLocalizations.of(tester.element(view));
      expect(japanese.localeName, 'ja');
      expect(
        tester.widget<LyricView>(view).controller.activeLine?.text,
        japanese.r7PreviewActive,
      );
      await tester.tap(find.text(japanese.r7ResetLyricStyle));
      await tester.pumpAndSettle();
      await tester.tap(find.text(japanese.done));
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
