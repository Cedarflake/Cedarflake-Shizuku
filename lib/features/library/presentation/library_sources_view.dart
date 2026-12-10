import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../../app/presentation/action_menu_button.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/library_snapshot.dart';
import 'library_empty_state.dart';

class LibrarySourcesView extends StatelessWidget {
  const LibrarySourcesView({
    required this.snapshot,
    required this.onRescan,
    this.onRemove,
    super.key,
  });

  final LibrarySnapshot snapshot;
  final ValueChanged<String>? onRescan;
  final ValueChanged<int>? onRemove;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final emptyState = LibraryEmptyState(
      icon: Symbols.folder_rounded,
      title: strings.emptySourcesTitle,
      description: strings.emptySources,
    );
    if (snapshot.sources.isEmpty && snapshot.issues.isEmpty) return emptyState;
    return ListView(
      key: const PageStorageKey('library-folders'),
      children: [
        for (final source in snapshot.sources)
          Card.filled(
            key: ValueKey('source-${source.id}'),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const Icon(Symbols.folder_rounded),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.windows.basename(source.path),
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${source.path} · ${_state(strings, source.state)}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  ActionMenuButton(
                    key: ValueKey('source-menu-${source.id}'),
                    tooltip: strings.sourceActions,
                    children: [
                      MenuItemButton(
                        key: ValueKey('source-rescan-${source.id}'),
                        onPressed: onRescan == null
                            ? null
                            : () => onRescan!(source.path),
                        child: Text(strings.scanAgain),
                      ),
                      MenuItemButton(
                        key: ValueKey('source-remove-${source.id}'),
                        onPressed: onRemove == null
                            ? null
                            : () => onRemove!(source.id),
                        child: Text(strings.removeSource),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        if (snapshot.issues.isNotEmpty)
          ExpansionTile(
            title: Text(strings.scanIssues),
            children: [
              for (final issue in snapshot.issues)
                ListTile(
                  title: Text(issue.path),
                  subtitle: Text(
                    issue.kind == ScanIssueKind.skipped
                        ? strings.skippedFile
                        : strings.unreadableMetadata,
                  ),
                ),
            ],
          ),
        if (snapshot.sources.isEmpty) emptyState,
      ],
    );
  }

  String _state(AppLocalizations s, SourceScanState state) => switch (state) {
    SourceScanState.scanning => s.scanRunning,
    SourceScanState.complete => s.scanComplete,
    SourceScanState.stopped => s.scanStopped,
    SourceScanState.unavailable => s.sourceUnavailable,
    SourceScanState.interrupted || SourceScanState.failed => s.scanInterrupted,
  };
}
