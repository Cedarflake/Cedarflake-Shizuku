import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../../app/presentation/action_menu_button.dart';
import '../../../app/presentation/explorer_actions.dart';
import '../../../l10n/app_localizations.dart';
import '../application/library_controller.dart';
import '../domain/library_snapshot.dart';
import 'library_empty_state.dart';
import 'library_item_shape.dart';

class LibrarySourcesView extends StatelessWidget {
  const LibrarySourcesView({
    required this.snapshot,
    required this.onViewIssues,
    required this.onOpen,
    required this.sources,
    this.onLocate,
    this.onClean,
    this.onRetryIssues,
    required this.onRescan,
    this.onRemove,
    super.key,
  });

  final LibrarySnapshot snapshot;
  final List<SourceSummary> sources;
  final ValueChanged<SourceSummary> onOpen;
  final ValueChanged<int>? onLocate;
  final void Function(SourceSummary, SourceCleanup, int)? onClean;
  final ValueChanged<SourceSummary>? onRetryIssues;
  final ValueChanged<SourceSummary> onViewIssues;
  final ValueChanged<String>? onRescan;
  final ValueChanged<int>? onRemove;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    if (snapshot.sources.isEmpty) {
      return LibraryEmptyState(
        icon: Symbols.folder_rounded,
        title: strings.emptySourcesTitle,
        description: strings.emptySources,
      );
    }
    final missing = <int, int>{};
    for (final t in snapshot.tracks) {
      if (t.missing) {
        missing.update(t.sourceId, (n) => n + 1, ifAbsent: () => 1);
      }
    }
    return ListView(
      key: const PageStorageKey('library-folders'),
      children: [
        for (final (index, source) in sources.indexed)
          Card.filled(
            key: ValueKey('source-${source.id}'),
            margin: EdgeInsets.zero,
            elevation: 0,
            color: Theme.of(context).colorScheme.surfaceContainerLow,
            shape: libraryItemShape(index, snapshot.sources.length),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => onOpen(source),
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 24, 16),
                child: Row(
                  children: [
                    Icon(
                      source.state == SourceScanState.unavailable
                          ? Symbols.folder_off_rounded
                          : Symbols.folder_rounded,
                      semanticLabel: switch (source.state) {
                        SourceScanState.unavailable =>
                          strings.folderUnavailable,
                        SourceScanState.failed ||
                        SourceScanState.interrupted ||
                        SourceScanState.stopped => strings.scanIncomplete,
                        _ => null,
                      },
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            p.windows.basename(source.path),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(
                                  color:
                                      source.state ==
                                          SourceScanState.unavailable
                                      ? Theme.of(context).disabledColor
                                      : null,
                                ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            source.path,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color:
                                      source.state ==
                                          SourceScanState.unavailable
                                      ? Theme.of(context).disabledColor
                                      : null,
                                ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    if (source.state != SourceScanState.scanning &&
                        (source.hasIssues ||
                            (source.state != SourceScanState.unavailable &&
                                missing.containsKey(source.id))))
                      _issuesMenu(context, source, missing[source.id] ?? 0),
                    ActionMenuButton(
                      key: ValueKey('source-menu-${source.id}'),
                      tooltip: strings.sourceActions,
                      children: [
                        ExplorerActions.item(
                          context,
                          source.path,
                          folder: true,
                          enabled: source.state != SourceScanState.unavailable,
                        ),
                        MenuItemButton(
                          key: ValueKey('source-rescan-${source.id}'),
                          onPressed: onRescan == null
                              ? null
                              : () => onRescan!(source.path),
                          leadingIcon: const Icon(Symbols.refresh_rounded),
                          child: Text(
                            source.state == SourceScanState.stopped ||
                                    source.state == SourceScanState.interrupted
                                ? strings.resumeScan
                                : strings.scanAgain,
                          ),
                        ),
                        if (source.state == SourceScanState.unavailable)
                          MenuItemButton(
                            key: ValueKey('source-locate-${source.id}'),
                            onPressed: onLocate == null
                                ? null
                                : () => onLocate!(source.id),
                            leadingIcon: const Icon(
                              Symbols.drive_file_move_rounded,
                            ),
                            child: Text(strings.locateSource),
                          ),
                        MenuItemButton(
                          key: ValueKey('source-remove-${source.id}'),
                          onPressed: onRemove == null
                              ? null
                              : () => onRemove!(source.id),
                          leadingIcon: const Icon(
                            Symbols.remove_circle_rounded,
                          ),
                          child: Text(strings.removeSource),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _issuesMenu(BuildContext context, SourceSummary source, int missing) {
    final strings = AppLocalizations.of(context);
    final online = source.state != SourceScanState.unavailable;
    final unplayable = source.unplayableCount;
    return ActionMenuButton(
      key: ValueKey('source-problems-${source.id}'),
      tooltip: strings.scanIssues,
      icon: Icon(
        Symbols.warning_rounded,
        color: Theme.of(context).brightness == Brightness.dark
            ? Colors.amber.shade300
            : const Color(0xFF905400),
      ),
      children: [
        if (source.hasIssues) ...[
          MenuItemButton(
            key: ValueKey('source-issues-${source.id}'),
            onPressed: () => onViewIssues(source),
            leadingIcon: const Icon(Symbols.info_rounded),
            child: Text(strings.seeScanIssues),
          ),
          if (online)
            MenuItemButton(
              key: ValueKey('source-retry-${source.id}'),
              onPressed: onRetryIssues == null
                  ? null
                  : () => onRetryIssues!(source),
              leadingIcon: const Icon(Symbols.replay_rounded),
              child: Text(strings.retryAllIssues),
            ),
        ],
        if (online && (missing > 0 || unplayable > 0)) ...[
          if (source.hasIssues) const Divider(height: 1),
          if (missing > 0)
            MenuItemButton(
              key: ValueKey('source-clean-${source.id}'),
              onPressed: onClean == null
                  ? null
                  : () => onClean!(source, SourceCleanup.missing, missing),
              leadingIcon: const Icon(Symbols.link_off_rounded),
              child: Text(strings.cleanMissing),
            ),
          if (unplayable > 0)
            MenuItemButton(
              key: ValueKey('source-unplayable-${source.id}'),
              onPressed: onClean == null
                  ? null
                  : () =>
                        onClean!(source, SourceCleanup.unplayable, unplayable),
              leadingIcon: const Icon(Symbols.music_off_rounded),
              child: Text(strings.cleanUnplayable),
            ),
        ],
      ],
    );
  }
}
