import 'dart:math' as math;

import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/appearance_preferences.dart';

extension LyricTypography on LyricStyle {
  TextAlign get textAlign => switch (alignment) {
    LyricAlignment.left => TextAlign.left,
    LyricAlignment.center => TextAlign.center,
    LyricAlignment.right => TextAlign.right,
  };

  double get spacing => spacingTenths / 10;

  double displaySize(BuildContext context) {
    final scale = (MediaQuery.sizeOf(context).width / 930).clamp(.65, 1.18);
    return (size * scale).clamp(14.0, 42.0).toDouble();
  }

  TextStyle plainStyle(BuildContext context) => textStyle(
    Theme.of(context),
    fontSize: displaySize(context),
  ).copyWith(height: spacing);

  LyricPreset timedPreset(BuildContext context) {
    final theme = Theme.of(context);
    final fontSize = displaySize(context);
    final activeStyle = textStyle(theme, fontSize: fontSize);
    final highContrast = MediaQuery.highContrastOf(context);
    final inactiveAlpha = theme.brightness == Brightness.dark ? .56 : .68;
    return LyricPreset(
      textAlign: textAlign,
      contentAlignment: switch (alignment) {
        LyricAlignment.left => LyricContentAlignment.start,
        LyricAlignment.center => LyricContentAlignment.center,
        LyricAlignment.right => LyricContentAlignment.end,
      },
      padding: const EdgeInsets.symmetric(horizontal: 16),
      lineSpacing: lineSpacing(fontSize),
      textStyle: activeStyle.copyWith(
        fontSize: fontSize * .84,
        fontWeight: FontWeight(math.max(400, weight - 160)),
        color: theme.colorScheme.onSurfaceVariant.withValues(
          alpha: highContrast ? 1 : inactiveAlpha,
        ),
      ),
      activeTextStyle: activeStyle,
      edgeFade: highContrast
          ? const LyricEdgeFade.none()
          : const LyricEdgeFade.fraction(top: .16, bottom: .22),
      countdown: const LyricCountdown.none(),
    );
  }

  double lineSpacing(double fontSize) =>
      math.max(6.0, (spacing - 1.43) * fontSize);

  TextStyle textStyle(ThemeData theme, {required double fontSize}) =>
      theme.textTheme.titleMedium!.copyWith(
        fontFamily: switch (font) {
          LyricFont.inherit => null,
          LyricFont.yahei => 'Microsoft YaHei',
          LyricFont.dengxian => 'DengXian',
          LyricFont.simsun => 'SimSun',
          LyricFont.kaiti => 'KaiTi',
        },
        fontSize: fontSize,
        fontWeight: FontWeight(weight),
        height: 1.31 + (spacing - 1.2) * .16,
        color: theme.colorScheme.onSurface,
      );
}
