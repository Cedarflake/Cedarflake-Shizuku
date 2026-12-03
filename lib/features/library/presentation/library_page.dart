import 'dart:io';

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../application/library_controller.dart';
import '../domain/library_snapshot.dart';

class LibraryPage extends StatefulWidget {
  const LibraryPage({
    required this.controller,
    required this.selectFolder,
    this.playTrack,
    super.key,
  });
  final LibraryController controller;
  final Future<String?> Function() selectFolder;
  final void Function(TrackSummary)? playTrack;
  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  bool _sources = false;
  bool _picking = false;
  bool _expanded = false;
  final _importFocus = FocusNode();
  final _menuFocus = FocusNode();
  final _navigationScaffold = GlobalKey<ScaffoldState>();

  @override
  void dispose() {
    _importFocus.dispose();
    _menuFocus.dispose();
    super.dispose();
  }

  Future<void> _import() async {
    setState(() => _picking = true);
    var cancelled = true;
    try {
      final path = await widget.selectFolder();
      cancelled = path == null;
      if (mounted && path != null) await widget.controller.importFolder(path);
    } catch (_) {
      if (mounted) widget.controller.selectionFailed();
    } finally {
      if (mounted) {
        setState(() => _picking = false);
        if (cancelled) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _importFocus.requestFocus();
          });
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final controller = widget.controller;
        final snapshot = controller.snapshot;
        final busy =
            _picking ||
            !controller.isReady ||
            controller.loading ||
            controller.importing ||
            controller.isRetiring ||
            snapshot.scanning;
        return LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 1000;
            final extended = _expanded && wide;
            if (wide &&
                _navigationScaffold.currentState?.isDrawerOpen == true) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) _navigationScaffold.currentState?.closeDrawer();
              });
            }
            return Scaffold(
              key: _navigationScaffold,
              primary: false,
              backgroundColor: colors.surface,
              drawerEnableOpenDragGesture: false,
              onDrawerChanged: (open) {
                if (!open) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) _menuFocus.requestFocus();
                  });
                }
              },
              drawer: Drawer(
                key: const ValueKey('navigation-drawer'),
                semanticLabel: strings.navigation,
                child: _navigationRail(
                  context,
                  busy: busy,
                  extended: true,
                  modal: true,
                  onMenuPressed: () =>
                      _navigationScaffold.currentState?.closeDrawer(),
                ),
              ),
              body: Row(
                children: [
                  _navigationRail(
                    context,
                    busy: busy,
                    extended: extended,
                    onMenuPressed: wide
                        ? () => setState(() => _expanded = !_expanded)
                        : () => _navigationScaffold.currentState?.openDrawer(),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 24, 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _sources ? strings.musicSources : strings.library,
                            style: Theme.of(context).textTheme.headlineMedium,
                          ),
                          const SizedBox(height: 8),
                          Text(strings.trackCount(snapshot.total)),
                          if (controller.loading)
                            const LinearProgressIndicator(),
                          if (controller.failure != null)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 12,
                                children: [
                                  Text(_failure(strings, controller.failure!)),
                                  if (controller.failure != 'busy' &&
                                      controller.failure != 'schema')
                                    TextButton(
                                      onPressed:
                                          controller.loading ||
                                              controller.isRetiring ||
                                              _picking
                                          ? null
                                          : _needsFolderSelection(
                                              controller.failure!,
                                            )
                                          ? _import
                                          : controller.retry,
                                      child: Text(
                                        _needsFolderSelection(
                                              controller.failure!,
                                            )
                                            ? strings.importFolder
                                            : strings.retry,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          if (snapshot.scanning || controller.stopping)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const LinearProgressIndicator(
                                    key: ValueKey('scan-progress'),
                                  ),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    spacing: 12,
                                    children: [
                                      Text(
                                        controller.stopping
                                            ? strings.stoppingScan
                                            : strings.scanningFiles(
                                                snapshot.sources
                                                    .where(
                                                      (source) =>
                                                          source.state ==
                                                          SourceScanState
                                                              .scanning,
                                                    )
                                                    .fold<int>(
                                                      0,
                                                      (count, s) =>
                                                          count + s.visited,
                                                    ),
                                              ),
                                      ),
                                      TextButton(
                                        key: const ValueKey('stop-scan'),
                                        onPressed:
                                            controller.stopping ||
                                                controller.isRetiring
                                            ? null
                                            : controller.stop,
                                        child: Text(strings.stopScan),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          const SizedBox(height: 16),
                          Expanded(
                            child: _sources
                                ? ListView(
                                    children: [
                                      for (final source in snapshot.sources)
                                        Card(
                                          child: Padding(
                                            padding: const EdgeInsets.all(16),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  source.path,
                                                  softWrap: true,
                                                ),
                                                const SizedBox(height: 8),
                                                Text(
                                                  _state(strings, source.state),
                                                ),
                                                Align(
                                                  alignment:
                                                      Alignment.centerRight,
                                                  child: TextButton(
                                                    onPressed: busy
                                                        ? null
                                                        : () => controller
                                                              .importFolder(
                                                                source.path,
                                                              ),
                                                    child: Text(
                                                      source.state ==
                                                              SourceScanState
                                                                  .complete
                                                          ? strings.scanAgain
                                                          : strings.resumeScan,
                                                    ),
                                                  ),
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
                                                  issue.kind ==
                                                          ScanIssueKind.skipped
                                                      ? strings.skippedFile
                                                      : strings
                                                            .unreadableMetadata,
                                                ),
                                              ),
                                          ],
                                        ),
                                      if (snapshot.sources.isEmpty)
                                        Padding(
                                          padding: const EdgeInsets.all(24),
                                          child: Text(strings.emptySources),
                                        ),
                                    ],
                                  )
                                : snapshot.total == 0
                                ? Center(
                                    child: SingleChildScrollView(
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Symbols.library_music_rounded,
                                            size: 64,
                                            color: colors.primary,
                                          ),
                                          const SizedBox(height: 20),
                                          Text(
                                            strings.emptyLibrary,
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleLarge,
                                          ),
                                          const SizedBox(height: 12),
                                          Text(
                                            strings.emptyLibraryHint,
                                            textAlign: TextAlign.center,
                                          ),
                                        ],
                                      ),
                                    ),
                                  )
                                : ListView.builder(
                                    itemCount: snapshot.tracks.length,
                                    itemBuilder: (context, index) {
                                      final track = snapshot.tracks[index];
                                      final art = track.artworkPath;
                                      final fallback = ColoredBox(
                                        color: colors.surfaceContainerHighest,
                                        child: const Center(
                                          child: Icon(
                                            Symbols.music_note_rounded,
                                          ),
                                        ),
                                      );
                                      return Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 4,
                                        ),
                                        child: ListTile(
                                          key: ValueKey('track-${track.id}'),
                                          onTap:
                                              widget.playTrack == null ||
                                                  controller.isRetiring
                                              ? null
                                              : () => widget.playTrack!(track),
                                          leading: ClipRRect(
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                            child: SizedBox.square(
                                              dimension: 52,
                                              child: art == null
                                                  ? fallback
                                                  : Image.file(
                                                      File(art),
                                                      cacheWidth: 104,
                                                      fit: BoxFit.cover,
                                                      errorBuilder: (
                                                        _,
                                                        error,
                                                        stack,
                                                      ) => fallback,
                                                    ),
                                            ),
                                          ),
                                          title: Text(
                                            track.title,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          subtitle: Text(
                                            [
                                              track.artist ??
                                                  strings.unknownArtist,
                                              track.album,
                                            ].whereType<String>().join(' · '),
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          trailing: Text(
                                            _duration(track.durationMs),
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                          ),
                          if (!_sources && snapshot.total > 100)
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                IconButton(
                                  tooltip: strings.previousPage,
                                  onPressed:
                                      !controller.isRetiring &&
                                          snapshot.page > 0
                                      ? () => controller.refresh(
                                          page: snapshot.page - 1,
                                        )
                                      : null,
                                  icon: const Icon(
                                    Symbols.chevron_left_rounded,
                                  ),
                                ),
                                Text(
                                  '${snapshot.page + 1} / ${(snapshot.total + 99) ~/ 100}',
                                ),
                                IconButton(
                                  tooltip: strings.nextPage,
                                  onPressed:
                                      !controller.isRetiring &&
                                          (snapshot.page + 1) * 100 <
                                              snapshot.total
                                      ? () => controller.refresh(
                                          page: snapshot.page + 1,
                                        )
                                      : null,
                                  icon: const Icon(
                                    Symbols.chevron_right_rounded,
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _navigationRail(
    BuildContext context, {
    required bool busy,
    required bool extended,
    required VoidCallback onMenuPressed,
    bool modal = false,
  }) {
    final strings = AppLocalizations.of(context);
    return NavigationRail(
      key: ValueKey(modal ? 'modal-navigation-rail' : 'navigation-rail'),
      extended: extended,
      scrollable: true,
      trailingAtBottom: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      labelType: extended
          ? NavigationRailLabelType.none
          : NavigationRailLabelType.all,
      selectedIndex: _sources ? 1 : 0,
      onDestinationSelected: (index) {
        setState(() => _sources = index == 1);
        if (modal) _navigationScaffold.currentState?.closeDrawer();
      },
      leading: Column(
        children: [
          IconButton(
            key: ValueKey(modal ? 'navigation-menu-close' : 'navigation-menu'),
            focusNode: modal ? null : _menuFocus,
            autofocus: modal,
            tooltip: extended ? strings.collapseNavigation : strings.navigation,
            onPressed: onMenuPressed,
            icon: const Icon(Symbols.menu_rounded),
          ),
          const SizedBox(height: 12),
          FloatingActionButton.small(
            key: ValueKey(modal ? 'drawer-import-folder' : 'import-folder'),
            heroTag: modal ? 'drawer-import-folder' : 'import-folder',
            focusNode: modal ? null : _importFocus,
            tooltip: strings.importFolder,
            onPressed: busy
                ? null
                : () {
                    if (modal) _navigationScaffold.currentState?.closeDrawer();
                    _import();
                  },
            child: const Icon(Symbols.create_new_folder_rounded),
          ),
          const SizedBox(height: 24),
        ],
      ),
      destinations: [
        NavigationRailDestination(
          icon: const Icon(Symbols.library_music_rounded),
          label: Text(
            strings.library,
            key: ValueKey(
              modal ? 'drawer-library-destination' : 'library-destination',
            ),
          ),
        ),
        NavigationRailDestination(
          icon: const Icon(Symbols.folder_rounded),
          label: Text(
            strings.musicSources,
            key: ValueKey(
              modal ? 'drawer-sources-destination' : 'sources-destination',
            ),
          ),
        ),
      ],
      trailing: Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: IconButton(
          key: ValueKey(modal ? 'drawer-about' : 'about'),
          tooltip: strings.aboutApp,
          onPressed: () => showAboutDialog(
            context: context,
            applicationName: strings.appName,
            applicationVersion: '0.1.0',
          ),
          icon: const Icon(Symbols.info_rounded),
        ),
      ),
    );
  }

  String _duration(int? milliseconds) {
    if (milliseconds == null) return '—';
    final seconds = milliseconds ~/ 1000;
    return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
  }

  bool _needsFolderSelection(String code) =>
      code == 'overlap' || code == 'selection' || code == 'sourceLimit';

  String _failure(AppLocalizations s, String code) => switch (code) {
    'overlap' => s.overlappingSource,
    'selection' => s.folderSelectionFailed,
    'busy' => s.scanBusy,
    'sourceLimit' => s.sourceLimit,
    'inUse' => s.libraryInUse,
    'schema' => s.newerLibrarySchema,
    _ => s.libraryUnavailable,
  };
  String _state(AppLocalizations s, SourceScanState state) => switch (state) {
    SourceScanState.scanning => s.scanRunning,
    SourceScanState.complete => s.scanComplete,
    SourceScanState.stopped => s.scanStopped,
    SourceScanState.unavailable => s.sourceUnavailable,
    SourceScanState.interrupted || SourceScanState.failed => s.scanInterrupted,
  };
}
