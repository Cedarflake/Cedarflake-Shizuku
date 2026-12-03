import 'dart:io';

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../../app/presentation/shizuku_layout.dart';
import '../application/library_controller.dart';
import '../domain/library_snapshot.dart';
import 'library_navigation.dart';

class LibraryPage extends StatefulWidget {
  const LibraryPage({
    required this.controller,
    required this.selectFolder,
    this.playTrack,
    this.footer,
    this.appBar,
    super.key,
  });
  final LibraryController controller;
  final Future<String?> Function() selectFolder;
  final void Function(TrackSummary)? playTrack;
  final Widget? footer;
  final Widget? appBar;
  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  bool _settings = false;
  bool _picking = false;
  final _importFocus = FocusNode();
  final _menuFocus = FocusNode();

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
            return Row(
              children: [
                _navigationRail(busy: busy, wide: wide),
                Expanded(
                  child: Column(
                    children: [
                      widget.appBar ??
                          const SizedBox(height: windowAppBarHeight),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(0, 0, 16, 12),
                          child: Card.filled(
                            margin: EdgeInsets.zero,
                            color: colors.surfaceContainerLow,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(28),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(
                                24,
                                24,
                                24,
                                20,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      minHeight: 56,
                                    ),
                                    child: Align(
                                      alignment:
                                          AlignmentDirectional.centerStart,
                                      child: Text(
                                        _settings
                                            ? strings.settings
                                            : strings.library,
                                        style: Theme.of(context)
                                            .textTheme
                                            .headlineMedium,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  if (!_settings)
                                    Text(strings.trackCount(snapshot.total)),
                                  if (controller.loading)
                                    const LinearProgressIndicator(),
                                  if (controller.failure != null)
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 12,
                                      ),
                                      child: Wrap(
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        spacing: 12,
                                        children: [
                                          Text(
                                            _failure(
                                              strings,
                                              controller.failure!,
                                            ),
                                          ),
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
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 12,
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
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
                                                                  source
                                                                      .state ==
                                                                  SourceScanState
                                                                      .scanning,
                                                            )
                                                            .fold<int>(
                                                              0,
                                                              (count, s) =>
                                                                  count +
                                                                  s.visited,
                                                            ),
                                                      ),
                                              ),
                                              TextButton(
                                                key: const ValueKey(
                                                  'stop-scan',
                                                ),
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
                                    child: _settings
                                        ? ListView(
                                            children: [
                                              Text(
                                                strings.musicSources,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .titleLarge,
                                              ),
                                              const SizedBox(height: 12),
                                              Align(
                                                alignment: AlignmentDirectional
                                                    .centerStart,
                                                child: FilledButton.tonalIcon(
                                                  onPressed: busy
                                                      ? null
                                                      : _import,
                                                  icon: const Icon(
                                                    Symbols
                                                        .create_new_folder_rounded,
                                                  ),
                                                  label: Text(
                                                    strings.importFolder,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(height: 16),
                                              for (final source
                                                  in snapshot.sources)
                                                Card(
                                                  child: Padding(
                                                    padding:
                                                        const EdgeInsets.all(
                                                          16,
                                                        ),
                                                    child: Column(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .start,
                                                      children: [
                                                        Text(
                                                          source.path,
                                                          softWrap: true,
                                                        ),
                                                        const SizedBox(
                                                          height: 8,
                                                        ),
                                                        Text(
                                                          _state(
                                                            strings,
                                                            source.state,
                                                          ),
                                                        ),
                                                        Align(
                                                          alignment: Alignment
                                                              .centerRight,
                                                          child: TextButton(
                                                            onPressed: busy
                                                                ? null
                                                                : () => controller
                                                                      .importFolder(
                                                                        source
                                                                            .path,
                                                                      ),
                                                            child: Text(
                                                              source.state ==
                                                                      SourceScanState
                                                                          .complete
                                                                  ? strings
                                                                        .scanAgain
                                                                  : strings
                                                                        .resumeScan,
                                                            ),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                              if (snapshot.issues.isNotEmpty)
                                                ExpansionTile(
                                                  title: Text(
                                                    strings.scanIssues,
                                                  ),
                                                  children: [
                                                    for (final issue
                                                        in snapshot.issues)
                                                      ListTile(
                                                        title: Text(issue.path),
                                                        subtitle: Text(
                                                          issue.kind ==
                                                                  ScanIssueKind
                                                                      .skipped
                                                              ? strings
                                                                    .skippedFile
                                                              : strings
                                                                    .unreadableMetadata,
                                                        ),
                                                      ),
                                                  ],
                                                ),
                                              if (snapshot.sources.isEmpty)
                                                Padding(
                                                  padding: const EdgeInsets.all(
                                                    24,
                                                  ),
                                                  child: Text(
                                                    strings.emptySources,
                                                  ),
                                                ),
                                              const Divider(),
                                              ListTile(
                                                key: const ValueKey('about'),
                                                leading: const Icon(
                                                  Symbols.info_rounded,
                                                ),
                                                title: Text(strings.aboutApp),
                                                onTap: () => showAboutDialog(
                                                  context: context,
                                                  applicationName:
                                                      strings.appName,
                                                  applicationVersion: '0.1.0',
                                                ),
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
                                                    Symbols
                                                        .library_music_rounded,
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
                                              final track =
                                                  snapshot.tracks[index];
                                              final art = track.artworkPath;
                                              final fallback = ColoredBox(
                                                color: colors
                                                    .surfaceContainerHighest,
                                                child: const Center(
                                                  child: Icon(
                                                    Symbols.music_note_rounded,
                                                  ),
                                                ),
                                              );
                                              return Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      vertical: 4,
                                                    ),
                                                child: ListTile(
                                                  key: ValueKey(
                                                    'track-${track.id}',
                                                  ),
                                                  onTap:
                                                      widget.playTrack ==
                                                              null ||
                                                          controller.isRetiring
                                                      ? null
                                                      : () => widget.playTrack!(
                                                          track,
                                                        ),
                                                  leading: ClipRRect(
                                                    borderRadius:
                                                        BorderRadius.circular(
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
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                  subtitle: Text(
                                                    [
                                                      track.artist ??
                                                          strings.unknownArtist,
                                                      track.album,
                                                    ].whereType<String>().join(
                                                      ' · ',
                                                    ),
                                                    maxLines: 2,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                  trailing: Text(
                                                    _duration(track.durationMs),
                                                  ),
                                                ),
                                              );
                                            },
                                          ),
                                  ),
                                  if (!_settings && snapshot.total > 100)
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
                        ),
                      ),
                      if (widget.footer case final footer?)
                        Padding(
                          padding: const EdgeInsets.only(right: 16, bottom: 16),
                          child: footer,
                        ),
                    ],
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _navigationRail({required bool busy, required bool wide}) {
    return LibraryNavigation(
      wide: wide,
      menuFocus: _menuFocus,
      importFocus: _importFocus,
      selectedIndex: _settings ? null : 0,
      onDestinationSelected: (index) => setState(() => _settings = false),
      onImport: busy ? null : _import,
      onSettings: () => setState(() => _settings = true),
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
