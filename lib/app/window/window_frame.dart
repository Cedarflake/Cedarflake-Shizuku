import 'dart:async';

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

import '../../l10n/app_localizations.dart';
import 'window_controller.dart';

class WindowFrame extends StatelessWidget {
  const WindowFrame({
    required this.controller,
    required this.child,
    this.nativeRegions = true,
    super.key,
  });

  final WindowController controller;
  final Widget child;
  final bool nativeRegions;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final title = SizedBox(
      height: 48,
      child: Align(
        alignment: Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Text(
            strings.appName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
    final content = ColoredBox(
      color: colors.surface,
      child: Column(
        children: [
          ListenableBuilder(
            listenable: controller,
            builder: (context, _) {
              final maximize = IconButton(
                key: const ValueKey('window-maximize'),
                tooltip: controller.isMaximized
                    ? strings.restoreWindow
                    : strings.maximizeWindow,
                onPressed: controller.isClosing
                    ? null
                    : controller.toggleMaximized,
                icon: Icon(
                  controller.isMaximized
                      ? Symbols.filter_none_rounded
                      : Symbols.crop_square_rounded,
                ),
              );
              return Row(
                children: [
                  Expanded(
                    child: nativeRegions ? DragToMoveArea(child: title) : title,
                  ),
                  IconButton(
                    key: const ValueKey('window-minimize'),
                    tooltip: strings.minimizeWindow,
                    onPressed: controller.isClosing
                        ? null
                        : controller.minimize,
                    icon: const Icon(Symbols.remove_rounded),
                  ),
                  if (nativeRegions)
                    MaximizeButtonArea(child: maximize)
                  else
                    maximize,
                  IconButton(
                    key: const ValueKey('window-close'),
                    tooltip: strings.closeWindow,
                    onPressed: controller.isClosing
                        ? null
                        : () => unawaited(controller.requestClose()),
                    icon: const Icon(Symbols.close_rounded),
                  ),
                  const SizedBox(width: 8),
                ],
              );
            },
          ),
          Expanded(child: child),
        ],
      ),
    );
    return nativeRegions ? DragToResizeArea(child: content) : content;
  }
}
