import 'dart:async';

import 'package:cedarflake_shizuku/app/presentation/shizuku_app.dart';
import 'package:cedarflake_shizuku/app/presentation/explorer_actions.dart';
import 'package:cedarflake_shizuku/app/window/file_explorer.dart';
import 'package:cedarflake_shizuku/app/window/window_controller.dart';
import 'package:cedarflake_shizuku/features/library/application/library_controller.dart';
import 'package:cedarflake_shizuku/features/library/application/ports/library_gateway.dart';
import 'package:cedarflake_shizuku/features/library/application/ports/personal_files.dart';
import 'package:cedarflake_shizuku/features/library/domain/library_snapshot.dart';
import 'package:cedarflake_shizuku/features/settings/application/theme_controller.dart';
import 'package:cedarflake_shizuku/features/settings/domain/app_theme_mode.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_window_backend.dart';

const browserSourcePath = r'C:\Music\原版专辑';

LibrarySnapshot browserSnapshot(
  SourceScanState state, {
  bool hasIssues = false,
}) => LibrarySnapshot(
  sources: [
    SourceSummary(
      id: 1,
      path: browserSourcePath,
      state: state,
      visited: 12,
      hasIssues: hasIssues,
    ),
  ],
  tracks: const [
    TrackSummary(
      id: 2,
      sourceId: 1,
      path: r'C:\Music\原版专辑\星の航路.flac',
      title: '星の航路',
      artist: 'Original Artist',
      album: 'Original Album',
      durationMs: 125000,
    ),
  ],
);

Future<LibraryController> pumpLibrary(
  WidgetTester tester,
  BrowserGateway gateway, {
  PersonalFiles? files,
  Future<String?> Function()? selectFolder,
  OpenInExplorer explorer = openInExplorer,
  bool settle = true,
  ThemeController? theme,
}) async {
  final controller = LibraryController(() async => gateway, files: files);
  final window = WindowController(FakeWindowBackend());
  addTearDown(() async {
    await controller.retire();
    controller.dispose();
    await window.retire();
    window.dispose();
  });
  await controller.initialize();
  await tester.pumpWidget(
    ShizukuApp(
      window: window,
      theme: theme,
      explorer: explorer,
      readSongFile: (_) async => null,
      library: controller,
      nativeRegions: false,
      selectFolder: selectFolder ?? () async => null,
    ),
  );
  if (settle) await tester.pumpAndSettle();
  return controller;
}

class BrowserGateway implements LibraryGateway {
  @override
  Future<int?> reviewIssues() async => null;
  @override
  Future<void> retryTrack(int id) async {}
  @override
  Future<int> retryScanIssues(SourceSummary source, {String? path}) async {
    retried.add((source.id, path));
    issues = issues
        .where(
          (i) => i.sourceId != source.id || (path != null && i.path != path),
        )
        .toList();
    return 0;
  }

  final retried = <(int, String?)>[];

  BrowserGateway(this.value);
  LibrarySnapshot value;
  int reads = 0;
  List<ScanIssue> issues = const [];
  @override
  Future<ScanIssuePage> scanIssues(int sourceId, {int page = 0}) async {
    final rows = issues.where((issue) => issue.sourceId == sourceId).toList();
    if (rows.isEmpty) return const ScanIssuePage.empty();
    final number = page.clamp(0, (rows.length - 1) ~/ ScanIssuePage.size);
    return ScanIssuePage(
      number: number,
      total: rows.length,
      items: rows
          .skip(number * ScanIssuePage.size)
          .take(ScanIssuePage.size)
          .toList(),
    );
  }

  final _changes = StreamController<void>.broadcast();
  final importedPaths = <String>[];
  final removedSourceIds = <int>[];
  Completer<void>? stopCompletion;
  int stopCalls = 0;
  void Function()? onImport;

  @override
  Stream<void> get changes => _changes.stream;
  @override
  Future<LibrarySnapshot> snapshot() async {
    reads++;
    return value;
  }

  @override
  Future<void> importFolder(String path) async {
    importedPaths.add(path);
    onImport?.call();
  }

  @override
  Future<void> removeSource(int sourceId) async {
    removedSourceIds.add(sourceId);
    final tracks = value.tracks
        .where((track) => track.sourceId != sourceId)
        .toList();
    value = LibrarySnapshot(
      sources: value.sources.where((source) => source.id != sourceId).toList(),
      tracks: tracks,
    );
    _changes.add(null);
  }

  @override
  Future<void> stop() async {
    stopCalls++;
    await stopCompletion?.future;
    value = browserSnapshot(SourceScanState.stopped);
    _changes.add(null);
  }

  @override
  Future<void> close() => _changes.close();
}

Future<void> chooseTheme(WidgetTester tester, String label) async {
  final appearance = find.byKey(const ValueKey('settings-appearance'));
  if (appearance.evaluate().isNotEmpty) {
    await tester.tap(appearance);
    await tester.pumpAndSettle();
  }
  await tester.ensureVisible(find.text(label).last);
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).hitTestable().last);
  await tester.pumpAndSettle();
}

class BrowserThemeStore implements ThemePreferenceStore {
  AppThemeMode saved = AppThemeMode.system;
  bool canSave = true;

  @override
  AppThemeMode load() => saved;

  @override
  bool save(AppThemeMode mode) {
    if (!canSave) return false;
    saved = mode;
    return true;
  }
}
