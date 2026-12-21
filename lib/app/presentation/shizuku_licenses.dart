import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

import '../../l10n/app_localizations.dart';
import '../window/window_frame.dart';
import 'shizuku_layout.dart';
import 'shizuku_scroll_behavior.dart';

const shizukuVersion = '0.1.0-alpha.1';

void showShizukuLicenses(BuildContext context) {
  final frame = context.findAncestorWidgetOfExactType<WindowFrame>();
  final nativeRegions = frame?.nativeRegions ?? false;
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      allowSnapshotting: false,
      builder: (context) {
        final theme = Theme.of(context);
        return Theme(
          data: theme.copyWith(
            scaffoldBackgroundColor: theme.colorScheme.surface,
            visualDensity: VisualDensity.standard,
          ),
          child: CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.escape): () =>
                  Navigator.maybePop(context),
            },
            child: Stack(
              fit: StackFit.expand,
              children: [
                ScrollConfiguration(
                  behavior: const ShizukuScrollBehavior(symmetricGutter: true),
                  child: Focus(
                    autofocus: true,
                    skipTraversal: true,
                    child: LicensePage(
                      applicationName:
                          'Cedarflake ${AppLocalizations.of(context).appName}',
                      applicationVersion: shizukuVersion,
                    ),
                  ),
                ),
                if (nativeRegions)
                  PositionedDirectional(
                    top: 0,
                    start: kToolbarHeight,
                    end: windowControlsWidth,
                    height: kToolbarHeight,
                    child: DragToMoveArea(child: const SizedBox.expand()),
                  ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
