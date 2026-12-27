import 'package:cedarflake_shizuku/audio/song_identity.dart';
import 'package:cedarflake_shizuku/features/library/application/library_failure.dart';
import 'package:cedarflake_shizuku/features/library/domain/library_snapshot.dart';
import 'package:cedarflake_shizuku/features/library/domain/personal_library.dart';
import 'package:cedarflake_shizuku/features/library/presentation/dialogs/playlist_actions.dart';
import 'package:cedarflake_shizuku/features/library/presentation/pages/playlist_page.dart';
import 'package:cedarflake_shizuku/l10n/app_localizations.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/browser_fixture.dart';
import '../../../support/playlist_fixture.dart';

Future<void> _navigate(WidgetTester tester, String page) async {
  await tester.tap(find.byKey(ValueKey('$page-destination')).hitTestable());
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('gallery actions and the detail cover edit the same playlist', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(720, 560);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const playlist = Playlist(
      id: 7,
      name: 'Mix',
      description: 'A short note',
      trackIds: [],
      revision: 3,
      customCover: true,
    );
    final catalog = PlaylistCatalogFixture(
      const LibrarySnapshot(personal: PersonalLibrary(playlists: [playlist])),
    );
    await pumpLibrary(tester, catalog);
    await _navigate(tester, 'playlists');
    final s = AppLocalizations.of(tester.element(find.byType(PlaylistPage)));
    final name = find.byKey(const ValueKey('playlist-name'));
    final editor = find.byKey(const ValueKey('playlist-edit-cover'));
    Future<void> tap(Finder target) async {
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await tap(find.byKey(const ValueKey('playlist-menu-7')));
    await tap(find.text(s.editPlaylist));
    expect(editor, findsNothing);
    await tester.enterText(name, 'Discarded');
    await tap(find.text(s.libraryCancel));
    expect(catalog.changesRequested, isEmpty);

    await tap(find.byKey(const ValueKey('playlist-7')));
    await tap(editor);
    expect(tester.widget<TextField>(name).controller!.text, playlist.name);
    await tap(find.byTooltip(s.coverReset));
    await tap(find.byKey(const ValueKey('save-playlist')));
    final change = catalog.changesRequested.single as SavePlaylist;
    expect(change.original, same(playlist));
    expect(change.draft.resetCover, isTrue);
    expect(change.draft.description, playlist.description);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an import remains exclusive and cancellable across navigation', (
    tester,
  ) async {
    final catalog = PlaylistCatalogFixture();
    final files = PlaylistFilesFixture();
    final library = await pumpLibrary(tester, catalog, files: files);
    await _navigate(tester, 'playlists');
    final s = AppLocalizations.of(tester.element(find.byType(PlaylistPage)));
    final action = find.text(s.importPlaylist);
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(catalog.imports, hasLength(1));
    await _navigate(tester, 'library');
    await _navigate(tester, 'playlists');
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(files.choices, 1);
    expect(catalog.imports, hasLength(1));
    expect(library.canMutate, isFalse);
    await _navigate(tester, 'home');
    await tester.tap(find.text(s.stopScan));
    await tester.pumpAndSettle();
    expect(library.canMutate, isFalse);
    expect(find.text(s.stoppingPlaylistImport), findsOneWidget);
    await tester.tap(find.text(s.stopScan));
    catalog.imports.last.completeError(LibraryFailure.stopped);
    await tester.pumpAndSettle();
    expect(catalog.playlistStops, 1);
    expect(catalog.stopCalls, 0);
    expect(library.canMutate, isTrue);
    expect(find.text(s.playlistImporting), findsNothing);
    expect(find.text(s.playlistImportError), findsNothing);

    await _navigate(tester, 'playlists');
    await tester.tap(action);
    await tester.pumpAndSettle();
    await _navigate(tester, 'library');
    catalog.imports.last.complete((
      playlistId: 1,
      added: 2,
      duplicates: 0,
      skipped: 0,
      unavailable: 0,
    ));
    await tester.pumpAndSettle();
    expect(find.text(s.playlistImported(2)), findsOneWidget);
    expect(library.canMutate, isTrue);
  });

  testWidgets(
    'the chooser recognizes file aliases but accepts a distinct copy',
    (tester) async {
      final catalog = PlaylistCatalogFixture(
        LibrarySnapshot(
          tracks: [
            for (var id = 1; id <= 3; id++)
              TrackSummary(
                id: id,
                sourceId: 1,
                title: 'Same title',
                path: '/music/$id.flac',
                identity: SongIdentity(
                  'song-$id',
                  fileKey: id == 3 ? 'copy' : 'same',
                ),
              ),
          ],
          personal: const PersonalLibrary(
            playlists: [
              Playlist(
                id: 1,
                name: 'Mix',
                description: '',
                trackIds: [1],
                revision: 1,
                customCover: false,
              ),
            ],
          ),
        ),
      );
      final library = await pumpLibrary(tester, catalog);
      await _navigate(tester, 'playlists');
      final context = tester.element(find.byType(PlaylistPage));
      final row = find.ancestor(
        of: find.text('Mix').hitTestable(),
        matching: find.byType(ListTile),
      );
      final alias = choosePlaylist(context, [library.trackById(2)!]);
      await tester.pumpAndSettle();
      expect(tester.widget<ListTile>(row).onTap, isNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await alias;
      expect(catalog.changesRequested, isEmpty);

      catalog.externalKeys['/other/alias.flac'] = 'same';
      final queued = chooseQueuePlaylist(context, library, [
        (id: null, path: '/other/alias.flac', expectedFileKey: null),
      ]);
      await tester.pumpAndSettle();
      expect(tester.widget<ListTile>(row).onTap, isNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await queued;
      final copy = choosePlaylist(context, [library.trackById(3)!]);
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pumpAndSettle();
      await copy;
      expect((catalog.changesRequested.single as AddToPlaylist).tracks, [3]);
    },
  );
}
