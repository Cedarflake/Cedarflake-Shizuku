import 'package:material_ui/material_ui.dart';

import '../../../app/presentation/scroll_tooltip_dismissal.dart';
import '../../../app/presentation/shizuku_scroll_behavior.dart';
import '../../../l10n/app_localizations.dart';
import '../application/library_controller.dart';
import '../domain/library_snapshot.dart';
import 'library_sources_view.dart';
import 'scan_issues_dialog.dart';
import 'library_songs_view.dart';

class LibraryPage extends StatelessWidget {
  const LibraryPage({
    required this.controller,
    required this.onImport,
    this.selectingFolder = false,
    this.playTrack,
    this.playNext,
    this.addToQueue,
    super.key,
  });

  final LibraryController controller;
  final VoidCallback onImport;
  final bool selectingFolder;
  final void Function(TrackSummary)? playTrack;
  final void Function(TrackSummary)? playNext;
  final void Function(TrackSummary)? addToQueue;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    return DefaultTabController(
      length: 2,
      child: Builder(
        builder: (context) => ListenableBuilder(
          listenable: controller,
          builder: (context, _) {
            final snapshot = controller.snapshot;
            final blocked =
                controller.failure == 'storage' ||
                controller.failure == 'inUse' ||
                controller.failure == 'schema';
            final empty = snapshot.tracks.isEmpty && snapshot.sources.isEmpty;
            final busy =
                selectingFolder ||
                !controller.isReady ||
                controller.loading ||
                controller.importing ||
                controller.isRetiring ||
                snapshot.scanning;
            return Padding(
              padding: const EdgeInsets.only(top: 20, bottom: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ListenableBuilder(
                    listenable: DefaultTabController.of(context),
                    builder: (context, _) {
                      final songsSelected =
                          DefaultTabController.of(context).index == 0;
                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 40),
                              child: Align(
                                alignment: AlignmentDirectional.centerStart,
                                child: Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.baseline,
                                  textBaseline: TextBaseline.alphabetic,
                                  children: [
                                    Text(
                                      strings.library,
                                      style: Theme.of(context)
                                          .textTheme
                                          .headlineMedium,
                                    ),
                                    if (songsSelected &&
                                        !(empty &&
                                            (blocked ||
                                                controller.loading))) ...[
                                      const SizedBox(width: 16),
                                      Flexible(
                                        child: Text(
                                          strings.trackCount(snapshot.total),
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodyMedium
                                              ?.copyWith(
                                                color: colors.onSurfaceVariant,
                                              ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  TabBar(
                    padding: const EdgeInsetsDirectional.only(
                      start: 8,
                      end: 24,
                    ),
                    isScrollable: true,
                    tabAlignment: TabAlignment.start,
                    tabs: [
                      Tab(
                        key: const ValueKey('library-songs-tab'),
                        text: strings.songs,
                      ),
                      Tab(
                        key: const ValueKey('library-folders-tab'),
                        text: strings.folders,
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Expanded(
                    child: Padding(
                      padding: empty && controller.loading
                          ? const EdgeInsets.symmetric(horizontal: 24)
                          : ShizukuScrollBehavior.contentPadding(
                              horizontal: 24,
                            ),
                      child: empty && controller.loading
                          ? const Center(child: CircularProgressIndicator())
                          : empty && blocked
                          ? Center(
                              child: SingleChildScrollView(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      _failure(strings, controller.failure!),
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                      textAlign: TextAlign.center,
                                    ),
                                    if (controller.failure != 'schema') ...[
                                      const SizedBox(height: 12),
                                      TextButton(
                                        onPressed: controller.isRetiring
                                            ? null
                                            : controller.retry,
                                        child: Text(strings.retry),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            )
                          : ScrollTooltipDismissal(
                              child: TabBarView(
                                children: [
                                  LibrarySongsView(
                                    controller: controller,
                                    snapshot: snapshot,
                                    playTrack: playTrack,
                                    playNext: playNext,
                                    addToQueue: addToQueue,
                                  ),
                                  LibrarySourcesView(
                                    snapshot: snapshot,
                                    onViewIssues: (source) => showScanIssues(
                                      context,
                                      controller,
                                      source,
                                    ),
                                    onRescan: busy
                                        ? null
                                        : (path) =>
                                              controller.importFolder(path),
                                    onRemove: busy
                                        ? null
                                        : controller.removeSource,
                                  ),
                                ],
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  String _failure(AppLocalizations s, String code) => switch (code) {
    'inUse' => s.libraryInUse,
    'schema' => s.newerLibrarySchema,
    _ => s.libraryUnavailable,
  };
}
