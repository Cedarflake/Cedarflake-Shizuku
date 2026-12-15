import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../desktop/desktop_settings.dart';
import '../window/player_window.dart';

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
      try {
        final selected = await navigator.currentState!.push(route);
        if (selected == null) return false;
        choice = selected;
      } finally {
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
        if (mini)
          Row(
            children: [
              Expanded(
                child: Text(
                  s.closePromptTitle,
                  style: theme.textTheme.titleLarge,
                ),
              ),
              IconButton(
                tooltip: s.libraryCancel,
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Symbols.close_rounded),
              ),
            ],
          )
        else ...[
          Text(s.closePromptTitle, style: theme.textTheme.headlineSmall),
          const SizedBox(height: 10),
        ],
        if (!widget.trayAvailable) Text(s.noSystemTray),
        CheckboxListTile(
          value: remember,
          dense: true,
          minTileHeight: mini ? 40 : null,
          visualDensity: mini ? VisualDensity.compact : null,
          onChanged: (value) => setState(() => remember = value ?? false),
          title: Text(s.rememberClose),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
        ),
        if (failed)
          Text(
            s.behaviorSaveError,
            style: TextStyle(color: theme.colorScheme.error),
          ),
        if (!mini) const SizedBox(height: 14),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          children: [
            TextButton(
              onPressed: () => widget.trayAvailable
                  ? _choose(CloseAction.tray)
                  : Navigator.pop(context),
              child: Text(
                widget.trayAvailable ? s.closeToTray : s.libraryCancel,
              ),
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
              padding: EdgeInsets.symmetric(
                horizontal: inset,
                vertical: vertical,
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
