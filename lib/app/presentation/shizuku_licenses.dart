import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import 'shizuku_icon.dart';

const shizukuVersion = '0.1.0';

void showShizukuLicenses(BuildContext context) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (context) {
        final theme = Theme.of(context);
        final surface = theme.colorScheme.surfaceBright;
        return Theme(
          data: theme.copyWith(
            scaffoldBackgroundColor: surface,
            cardColor: surface,
            shadowColor: Colors.transparent,
            appBarTheme: theme.appBarTheme.copyWith(backgroundColor: surface),
          ),
          child: CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.escape): () =>
                  Navigator.maybePop(context),
            },
            child: LicensePage(
              applicationName: AppLocalizations.of(context).appName,
              applicationVersion: shizukuVersion,
              applicationIcon: const ShizukuIcon(size: 48),
            ),
          ),
        );
      },
    ),
  );
}
