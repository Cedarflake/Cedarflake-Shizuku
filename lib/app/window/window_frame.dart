import 'dart:async';

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart' show MaximizeButtonArea;

import '../../l10n/app_localizations.dart';
import '../presentation/shizuku_layout.dart';
import 'player_window.dart';
import 'window_controller.dart';
import 'window_drag_region.dart';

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
    final form = PlayerWindowScope.maybeOf(context);
    final chrome = form == null || (!form.mini && !form.fullscreen);
    final content = Material(
      color: colors.surfaceDim,
      child: Stack(
        fit: StackFit.expand,
        children: [
          FocusTraversalOrder(order: const NumericFocusOrder(1), child: child),
          if (chrome && nativeRegions)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: windowAppBarTopPadding,
              child: const WindowDragRegion(),
            ),
          if (chrome)
            Positioned(
              top: windowAppBarTopPadding,
              right: 0,
              child: FocusTraversalOrder(
                order: const NumericFocusOrder(0),
                child: ListenableBuilder(
                  listenable: controller,
                  builder: (context, _) {
                    final maximize = IconButton(
                      key: const ValueKey('window-maximize'),
                      style: IconButton.styleFrom(
                        fixedSize: const Size.square(windowControlSize),
                      ),
                      tooltip: controller.isMaximized
                          ? strings.restoreWindow
                          : strings.maximizeWindow,
                      onPressed: controller.isClosing
                          ? null
                          : controller.toggleMaximized,
                      icon: Icon(
                        size: 18,
                        controller.isMaximized
                            ? Symbols.filter_none_rounded
                            : Symbols.crop_square_rounded,
                      ),
                    );
                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          key: const ValueKey('window-minimize'),
                          style: IconButton.styleFrom(
                            fixedSize: const Size.square(windowControlSize),
                          ),
                          tooltip: strings.minimizeWindow,
                          onPressed: controller.isClosing
                              ? null
                              : controller.minimize,
                          icon: const Icon(Symbols.remove_rounded, size: 20),
                        ),
                        if (nativeRegions)
                          // Resolving the current window after every paint can
                          // block on title queries while Windows joins Flutter.
                          MaximizeButtonArea(
                            window: PlayerWindowScope.nativeWindowOf(context),
                            child: maximize,
                          )
                        else
                          maximize,
                        IconButton(
                          key: const ValueKey('window-close'),
                          style: IconButton.styleFrom(
                            fixedSize: const Size.square(windowControlSize),
                          ),
                          tooltip: strings.closeWindow,
                          onPressed: controller.isClosing
                              ? null
                              : () => unawaited(controller.requestClose()),
                          icon: const Icon(Symbols.close_rounded, size: 20),
                        ),
                        const SizedBox(width: 8),
                      ],
                    );
                  },
                ),
              ),
            ),
        ],
      ),
    );
    return FocusTraversalGroup(
      policy: OrderedTraversalPolicy(),
      child: content,
    );
  }
}
