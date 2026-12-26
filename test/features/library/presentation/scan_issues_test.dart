import 'package:cedarflake_shizuku/app/presentation/explorer_actions.dart';
import 'package:cedarflake_shizuku/features/library/application/ports/library_gateway.dart';
import 'package:cedarflake_shizuku/features/library/domain/library_snapshot.dart';
import 'package:cedarflake_shizuku/l10n/app_localizations.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/browser_fixture.dart';

void main() {
  testWidgets(
    'the warning menu confirms only eligible cleanup and retries the source',
    (tester) async {
      final gateway = _CleanupGateway();
      final controller = await pumpLibrary(tester, gateway);
      Future<void> tapKey(String key) async {
        await tester.tap(find.byKey(ValueKey(key)));
        await tester.pumpAndSettle();
      }

      await tapKey('library-folders-tab');
      await tapKey('source-problems-1');
      await tapKey('source-unplayable-1');
      final s = AppLocalizations.of(tester.element(find.byType(AlertDialog)));
      expect(find.text(s.confirmCleanUnplayable('原版专辑', 2)), findsOneWidget);
      await tester.tap(find.text(s.libraryCancel));
      await tester.pumpAndSettle();
      expect(gateway.cleared, isEmpty);
      await tapKey('source-problems-1');
      await tapKey('source-unplayable-1');
      await tester.tap(find.text(s.libraryClean));
      await tester.pumpAndSettle();
      expect(gateway.cleared, [(1, 2)]);
      expect(gateway.removedSourceIds, isEmpty);
      await tapKey('source-problems-1');
      expect(find.byKey(const ValueKey('source-unplayable-1')), findsNothing);
      await tapKey('source-retry-1');
      expect(gateway.retried, [(1, null)]);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      gateway.value = browserSnapshot(
        SourceScanState.unavailable,
        hasIssues: true,
      );
      await controller.refresh();
      await tester.pumpAndSettle();
      await tapKey('source-problems-1');
      expect(find.byKey(const ValueKey('source-issues-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('source-retry-1')), findsNothing);
      expect(find.byKey(const ValueKey('source-clean-1')), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      gateway.value = browserSnapshot(SourceScanState.complete);
      await controller.refresh();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('source-problems-1')), findsNothing);
    },
  );

  testWidgets(
    'retrying a later scan issue keeps its neighbors and updates the source count',
    (tester) async {
      const count = ScanIssuePage.size + 2;
      final gateway =
          BrowserGateway(
              browserSnapshot(SourceScanState.complete, hasIssues: true),
            )
            ..issues = List.generate(
              count,
              (i) => ScanIssue(
                sourceId: 1,
                path: i == count - 1
                    ? '$browserSourcePath\\${'long title ' * 7}sample-$i.wav'
                    : '$browserSourcePath\\sample-$i.wav',
                kind: ScanIssueKind.metadata,
              ),
            );
      final target = gateway.issues[count - 2];
      final neighbor = gateway.issues.last;
      await pumpLibrary(tester, gateway);
      for (final key in [
        'library-folders-tab',
        'source-problems-1',
        'source-issues-1',
      ]) {
        await tester.tap(find.byKey(ValueKey(key)));
        await tester.pumpAndSettle();
      }
      final dialog = find.byType(AlertDialog);
      final s = AppLocalizations.of(tester.element(dialog));
      expect(find.text(s.scanIssueCount(count)), findsOneWidget);
      final list = find.descendant(of: dialog, matching: find.byType(ListView));
      final position = tester
          .state<ScrollableState>(
            find.descendant(of: list, matching: find.byType(Scrollable)).first,
          )
          .position;
      position.jumpTo(position.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(position.extentAfter, closeTo(0, 0.5));
      final row = find.byKey(ValueKey(target.path));
      await tester.tap(
        find.descendant(of: row, matching: find.byTooltip(s.retry)),
      );
      await tester.pumpAndSettle();
      expect(gateway.retried, [(1, target.path)]);
      expect(find.text(s.scanIssueCount(count - 1)), findsOneWidget);
      expect(row, findsNothing);
      final nextRetry = find.descendant(
        of: find.byKey(ValueKey(neighbor.path)),
        matching: find.byTooltip(s.retry),
      );
      expect(nextRetry.hitTestable(), findsOneWidget);
      await tester.tap(nextRetry);
      await tester.pumpAndSettle();
      expect(gateway.retried.last, (1, neighbor.path));
      expect(find.text(s.scanIssueCount(count - 2)), findsOneWidget);
      await tester.tap(find.text(s.retryAllIssues));
      await tester.pumpAndSettle();
      expect(gateway.retried.last, (1, null));
      expect(find.text(s.noScanIssues), findsOneWidget);
    },
  );

  testWidgets('scan result and warning menu open the same source issues', (
    tester,
  ) async {
    final opened = <(String, bool)>[];
    const issuePath = r'C:\Music\原版专辑\unreadable.flac';
    final gateway = BrowserGateway(browserSnapshot(SourceScanState.scanning))
      ..issues = const [
        ScanIssue(sourceId: 1, path: issuePath, kind: ScanIssueKind.inspection),
        ScanIssue(
          sourceId: 2,
          path: r'C:\Other\other.mp3',
          kind: ScanIssueKind.metadata,
        ),
      ];
    final controller = await pumpLibrary(
      tester,
      gateway,
      settle: false,
      explorer: (path, {required select}) async {
        opened.add((path, select));
        return true;
      },
    );
    await tester.pumpAndSettle();
    gateway.value = browserSnapshot(SourceScanState.complete, hasIssues: true);
    await controller.refresh();
    await tester.pumpAndSettle();
    final details = find.text('unreadable.flac');
    expect(details, findsNothing);
    await tester.tap(find.byType(SnackBarAction));
    await tester.pumpAndSettle();
    expect(details, findsOneWidget);
    expect(find.text('other.mp3'), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);

    await tester.tap(find.byKey(const ValueKey('library-folders-tab')));
    await tester.pumpAndSettle();
    expect(details, findsNothing);
    await tester.tap(find.byKey(const ValueKey('source-problems-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('source-issues-1')));
    await tester.pumpAndSettle();
    expect(details, findsOneWidget);
    expect(
      tester.widget<SelectableText>(find.byType(SelectableText)).data,
      issuePath,
    );
    final labels = AppLocalizations.of(
      tester.element(find.byType(AlertDialog)),
    );
    await tester.tap(find.byTooltip(labels.openInFileManager));
    await tester.pumpAndSettle();
    expect(opened, [(issuePath, true)]);
    await tester.tap(find.byTooltip(labels.retry));
    await tester.pumpAndSettle();
    expect(gateway.retried, [(1, issuePath)]);
    expect(gateway.issues.single.sourceId, 2);
    expect(details, findsNothing);
    await tester.tap(
      find.text(
        MaterialLocalizations.of(tester.element(find.byType(AlertDialog)))
            .closeButtonLabel,
      ),
    );
    await tester.pumpAndSettle();
    expect(details, findsNothing);
    await tester.tap(find.byKey(const ValueKey('library-songs-tab')));
    await tester.pumpAndSettle();
    expect(find.text('星の航路'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _CleanupGateway extends BrowserGateway
    implements SynchronizedLibraryGateway {
  _CleanupGateway()
    : super(
        const LibrarySnapshot(
          sources: [
            SourceSummary(
              id: 1,
              path: browserSourcePath,
              state: SourceScanState.complete,
              hasIssues: true,
              unplayableCount: 2,
            ),
          ],
        ),
      ) {
    issues = const [
      ScanIssue(
        sourceId: 1,
        path: r'C:\Music\tag.wav',
        kind: ScanIssueKind.metadata,
      ),
    ];
  }

  final cleared = <(int, int)>[];
  @override
  Future<void> startSynchronization() async {}
  @override
  Future<void> relocateSource(int sourceId, String path) async =>
      fail('Unexpected relocation');
  @override
  Future<void> cleanMissing(int sourceId, {int? expectedCount}) async =>
      fail('Unexpected missing cleanup');
  @override
  Future<int> cleanUnplayable(
    SourceSummary source, {
    required int expectedCount,
  }) async {
    cleared.add((source.id, expectedCount));
    value = browserSnapshot(SourceScanState.complete, hasIssues: true);
    return expectedCount;
  }
}
