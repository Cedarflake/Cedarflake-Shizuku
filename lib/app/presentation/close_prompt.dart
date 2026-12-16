import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../desktop/desktop_settings.dart';
import '../window/player_window.dart';
import 'shizuku_scroll_behavior.dart';

class ClosePrompt {
  final navigator = GlobalKey<NavigatorState>();
  DialogRoute<CloseAction>? _route;

  Future<bool> shouldExit(
    DesktopSettings settings, {
    required bool trayAvailable,
    required VoidCallback hide,
  }) async {
    var choice = settings.close;
    if (choice == CloseAction.ask ||
        (choice == CloseAction.tray && !trayAvailable)) {
      final context = navigator.currentState?.overlay?.context;
      if (context == null) return false;
      final route = _route = DialogRoute<CloseAction>(
        context: context,
        builder: (_) =>
            _CloseDialog(settings: settings, trayAvailable: trayAvailable),
      );
      // A hovered Tooltip consumes Escape before the route's DismissIntent.
      KeyEventResult cancelMini(KeyEvent event) {
        if (event is! KeyDownEvent ||
            event.logicalKey != LogicalKeyboardKey.escape ||
            !route.isCurrent) {
          return KeyEventResult.ignored;
        }
        route.navigator!.pop();
        return KeyEventResult.handled;
      }

      final mini =
          context
              .getInheritedWidgetOfExactType<PlayerWindowScope>()
              ?.notifier
              ?.mini ??
          false;
      if (mini) FocusManager.instance.addEarlyKeyEventHandler(cancelMini);
      try {
        final selected = await navigator.currentState!.push(route);
        if (selected == null) return false;
        choice = selected;
      } finally {
        if (mini) FocusManager.instance.removeEarlyKeyEventHandler(cancelMini);
        _route = null;
      }
    }
    if (choice == CloseAction.tray) hide();
    return choice == CloseAction.exit;
  }

  bool exitFromTray() {
    final route = _route;
    if (route == null || !route.isActive) return false;
    route.navigator!.removeRoute(route, CloseAction.exit);
    return true;
  }
}

class _CloseDialog extends StatefulWidget {
  const _CloseDialog({required this.settings, required this.trayAvailable});
  final DesktopSettings settings;
  final bool trayAvailable;

  @override
  State<_CloseDialog> createState() => _CloseDialogState();
}

class _CloseDialogState extends State<_CloseDialog> {
  bool remember = false;
  bool failed = false;

  void _choose(CloseAction action) {
    if (remember && !widget.settings.select(action)) {
      setState(() {
        remember = false;
        failed = true;
      });
      return;
    }
    Navigator.of(context).pop(action);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context);
    final mini = PlayerWindowScope.maybeOf(context)?.mini ?? false;
    final theme = Theme.of(context);
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          s.closePromptTitle,
          style: mini
              ? theme.textTheme.titleLarge
              : theme.textTheme.headlineSmall,
        ),
        if (!mini) const SizedBox(height: 10),
        if (!widget.trayAvailable) Text(s.noSystemTray),
        MergeSemantics(
          child: InkWell(
            canRequestFocus: false,
            excludeFromSemantics: true,
            overlayColor: const WidgetStatePropertyAll(Colors.transparent),
            splashFactory: NoSplash.splashFactory,
            onTap: () => setState(() => remember = !remember),
            child: Row(
              children: [
                Checkbox(
                  value: remember,
                  onChanged: (value) =>
                      setState(() => remember = value ?? false),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    s.rememberClose,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (failed)
          Text(
            s.behaviorSaveError,
            style: TextStyle(color: theme.colorScheme.error),
          ),
        if (!mini) const SizedBox(height: 14),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: mini ? 4 : 8,
          children: [
            if (mini || !widget.trayAvailable)
              TextButton(
                style: mini
                    ? TextButton.styleFrom(minimumSize: const Size(48, 40))
                    : null,
                onPressed: () => Navigator.pop(context),
                child: Text(s.libraryCancel),
              ),
            if (widget.trayAvailable)
              TextButton(
                onPressed: () => _choose(CloseAction.tray),
                child: Text(s.closeToTray),
              ),
            FilledButton(
              onPressed: () => _choose(CloseAction.exit),
              child: Text(s.trayExit),
            ),
          ],
        ),
      ],
    );
    if (mini) {
      return Dialog.fullscreen(
        child: LayoutBuilder(
          builder: (context, bounds) {
            final inset = bounds.maxWidth < 360 ? 16.0 : 22.0;
            final vertical = bounds.maxHeight < 156 ? 6.0 : 12.0;
            return SingleChildScrollView(
              padding: ShizukuScrollBehavior.contentPadding(
                horizontal: inset,
                top: vertical,
                bottom: vertical,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: (bounds.maxHeight - vertical * 2).clamp(
                    0.0,
                    double.infinity,
                  ),
                ),
                child: content,
              ),
            );
          },
        ),
      );
    }
    return Dialog(
      constraints: const BoxConstraints(maxWidth: 360),
      insetPadding: const EdgeInsets.all(24),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: content,
      ),
    );
  }
}
