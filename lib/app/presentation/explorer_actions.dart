import 'package:flutter/foundation.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import 'app_notifications.dart';

typedef OpenInExplorer = Future<bool> Function(
  String path, {
  required bool select,
});

extension FileManagerLabels on AppLocalizations {
  String get openInFileManager => switch (defaultTargetPlatform) {
    TargetPlatform.macOS => openInFinder,
    TargetPlatform.linux => openInFiles,
    _ => openInExplorer,
  };

  String get fileManagerUnavailable => switch (defaultTargetPlatform) {
    TargetPlatform.macOS => finderUnavailable,
    TargetPlatform.linux => filesUnavailable,
    _ => explorerUnavailable,
  };
}

class ExplorerActions extends InheritedWidget {
  const ExplorerActions({
    required this.open,
    required this.trackPath,
    required super.child,
    super.key,
  });

  final OpenInExplorer open;
  final String? Function(int) trackPath;

  static Future<bool> revealEntry(BuildContext context, String path) async {
    final actions = context.getInheritedWidgetOfExactType<ExplorerActions>()!;
    // Scan issues can refer to a file or a directory. The host checks the type.
    return await actions.open(path, select: true) ||
        await actions.open(path, select: false);
  }

  static Future<void> show(
    BuildContext context,
    String path, {
    int? trackId,
    bool folder = false,
  }) async {
    final actions = context.getInheritedWidgetOfExactType<ExplorerActions>()!;
    final notifications = AppNotifications.of(context);
    final message = AppLocalizations.of(context).fileManagerUnavailable;
    // A queue item may predate a folder move or source relocation.
    final target = trackId == null ? path : actions.trackPath(trackId) ?? path;
    if (!await actions.open(target, select: !folder) && notifications.mounted) {
      notifications.show(SnackBar(content: Text(message)));
    }
  }

  static MenuItemButton item(
    BuildContext context,
    String path, {
    int? trackId,
    bool folder = false,
    bool enabled = true,
  }) => MenuItemButton(
    onPressed: enabled
        ? () => show(context, path, trackId: trackId, folder: folder)
        : null,
    leadingIcon: const Icon(Symbols.folder_open_rounded),
    child: Text(AppLocalizations.of(context).openInFileManager),
  );

  @override
  bool updateShouldNotify(ExplorerActions oldWidget) =>
      open != oldWidget.open || trackPath != oldWidget.trackPath;
}
