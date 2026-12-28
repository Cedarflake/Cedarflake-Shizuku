import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/presentation/action_menu_button.dart';
import '../../../../app/presentation/explorer_actions.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/library_controller.dart';
import '../../domain/library_browse.dart';
import '../../domain/library_snapshot.dart';
import '../motion/collection_grid_motion.dart';
import 'collection_tile.dart';
import 'library_empty_state.dart';

class LibrarySourcesView extends StatelessWidget {
  const LibrarySourcesView({
    required this.onViewIssues,
    required this.onOpen,
    required this.sources,
    required this.groups,
    this.onLocate,
    this.onClean,
    this.onRetryIssues,
    required this.onRescan,
    this.onRemove,
    super.key,
  });

  final List<SourceSummary> sources;
  final List<LibraryGroup> groups;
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
    if (sources.isEmpty) {
      return LibraryEmptyState(
        icon: Symbols.folder_rounded,
        title: strings.emptySourcesTitle,
        description: strings.emptySources,
      );
    }
    final byId = {for (final source in sources) source.id: source};
    return CustomScrollView(
      physics: GalleryScrollPhysics(),
      key: const PageStorageKey('library-folders'),
      slivers: [
        CollectionGrid(
          style: CollectionGridStyle.folder,
          itemCount: groups.length,
          itemBuilder: (context, index) {
            final group = groups[index];
            final source = byId[group.key.sourceId]!;
            return FolderTile(
              key: ValueKey('source-${source.id}'),
              index: index,
              group: group,
              status: switch (source.state) {
                SourceScanState.unavailable => strings.folderUnavailable,
                SourceScanState.failed ||
                SourceScanState.interrupted ||
                SourceScanState.stopped => strings.scanIncomplete,
                _ => null,
              },
              onOpen: () => onOpen(source),
              actions: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (source.hasProblems)
                    SizedBox(
                      width: 40,
                      child: _issuesMenu(context, source, source.missingCount),
                    ),
                  SizedBox(width: 40, child: _sourceMenu(context, source)),
                  // Keep the overflow icon aligned with single-menu subfolders.
                  const SizedBox(width: 4),
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _sourceMenu(BuildContext context, SourceSummary source) {
    final strings = AppLocalizations.of(context);
    return ActionMenuButton(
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
          onPressed: onRescan == null ? null : () => onRescan!(source.path),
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
            onPressed: onLocate == null ? null : () => onLocate!(source.id),
            leadingIcon: const Icon(Symbols.drive_file_move_rounded),
            child: Text(strings.locateSource),
          ),
        MenuItemButton(
          key: ValueKey('source-remove-${source.id}'),
          onPressed: onRemove == null ? null : () => onRemove!(source.id),
          leadingIcon: const Icon(Symbols.remove_circle_rounded),
          child: Text(strings.removeSource),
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
