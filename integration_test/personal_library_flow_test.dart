import 'dart:io';

import 'package:cedarflake_shizuku/app/presentation/shizuku_app.dart';
import 'package:cedarflake_shizuku/app/window/native_window_backend.dart';
import 'package:cedarflake_shizuku/app/window/window_controller.dart';
import 'package:cedarflake_shizuku/features/library/adapters/files/local_personal_files.dart';
import 'package:cedarflake_shizuku/features/library/adapters/files/local_playlist.dart';
import 'package:cedarflake_shizuku/features/library/adapters/files/local_song_file_reader.dart';
import 'package:cedarflake_shizuku/features/library/adapters/catalog/sqlite_library_gateway.dart';
import 'package:cedarflake_shizuku/features/library/application/library_controller.dart';
import 'package:cedarflake_shizuku/features/library/domain/library_snapshot.dart';
import 'package:cedarflake_shizuku/features/tags/adapters/local_tag_editor.dart';
import 'package:cedarflake_shizuku/features/tags/domain/song_tags.dart';
import 'package:cedarflake_shizuku/l10n/app_localizations.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:window_manager/window_manager.dart' as desktop;

import 'support/window_waits.dart';

class _Files extends LocalPersonalFiles {
  _Files(this.path);
  final String path;

  @override
  Future<String?> choosePlaylist() async => path;
  @override
  Future<bool> exportPlaylist(
    String name,
    List<String> paths, {
    required bool relative,
  }) async {
    await writePlaylist(path, paths, relative: relative);
    return true;
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'a selection becomes a playlist, reorders, updates tags, exports and reopens',
    (tester) async {
      final scratch = await Directory.systemTemp.createTemp(
        'shizuku-personal-flow-',
      );
      final catalogPath = p.join(scratch.path, 'catalog');
      final music = await Directory(p.join(scratch.path, 'music')).create();
      final files = _Files(p.join(scratch.path, 'export.m3u8'));
      for (final name in ['1.flac', '2.mp3', '3.flac']) {
        await File(
          p.absolute(
            'test',
            'fixtures',
            'audio_metadata',
            'tagged${p.extension(name)}',
          ),
        ).copy(p.join(music.path, name));
      }
      const editor = LocalTagEditor();
      final library = LibraryController(
        () => SqliteLibraryGateway.open(catalogPath, editor: editor),
        files: files,
      );
      final backend = NativeWindowBackend.create();
      final window = WindowController(backend);
      addTearDown(() async {
        await library.retire();
        library.dispose();
        await window.retire();
        window.dispose();
        await scratch.delete(recursive: true);
      });
      await library.initialize();
      await tester.pumpWidget(
        ShizukuApp(
          window: window,
          library: library,
          selectFolder: () async => music.path,
          readSongFile: readLocalSongFile,
          explorer: (_, {required select}) async => false,
        ),
      );
      backend.show();
      final win = desktop.WindowManager.instance.getCurrent()!;
      const size = Size(960, 700);
      win.setSize(size.toNative(), false);
      await waitForWindowSize(tester, win, size);
      await tester.pumpAndSettle();
      final s = AppLocalizations.of(tester.element(find.byType(Scaffold).last));
      Finder key(String name) => find.byKey(ValueKey(name));

      Future<void> until(bool Function() ready, String description) async {
        final deadline = DateTime.now().add(const Duration(seconds: 15));
        while (!ready() && DateTime.now().isBefore(deadline)) {
          await tester.pump(const Duration(milliseconds: 25));
        }
        expect(ready(), isTrue, reason: description);
        await tester.pumpAndSettle();
      }

      Future<void> tap(Finder control) async {
        expect(
          control.hitTestable(),
          findsOneWidget,
          reason: control.toString(),
        );
        await tester.tap(control.hitTestable());
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      Future<void> esc() async {
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
      }

      await library.importFolder(music.path);
      await until(
        () => library.canMutate && library.snapshot.total == 3,
        'fixture import',
      );
      final originals = library.snapshot.tracks;
      final ids = originals.map((t) => t.id).toList();
      TrackSummary song(int id) => library.trackById(id)!;
      for (final id in ids.reversed) {
        await tap(key('track-choice-$id'));
      }
      await tap(find.byTooltip(s.likeSong));
      await until(
        () => library.snapshot.personal.liked.length == 3,
        'favorite selection',
      );
      await tap(find.byTooltip(s.addToPlaylist));
      await tap(find.text(s.newPlaylist));
      await tester.enterText(key('playlist-name'), 'Mix');
      await tester.pumpAndSettle();
      await tap(find.text(s.coverPick));
      final art = originals.firstWhere((t) => t.artworkPath != null);
      await tap(key('album-art-${art.id}'));
      await until(
        () => key('playlist-name').evaluate().isNotEmpty,
        'album cover selection',
      );
      expect(
        tester.widget<TextField>(key('playlist-name')).controller!.text,
        'Mix',
      );
      await tap(key('save-playlist'));
      await until(
        () => library.snapshot.personal.playlists.length == 1,
        'create playlist',
      );
      final list = library.snapshot.personal.playlists.single;
      expect(list.customCover, isTrue);
      expect(list.trackIds, ids);
      await esc();
      await tap(key('playlists-destination'));
      await tap(key('playlist-${list.id}'));
      await tap(key('playlist-menu'));
      await tap(find.text(s.editPlaylist));
      await tap(find.byTooltip(s.coverReset));
      await tap(key('save-playlist'));
      await until(
        () => !library.snapshot.personal.playlists.single.customCover,
        'restore automatic artwork',
      );
      Future<void> move(int from, int to, double overshoot) async {
        final revision = library.snapshot.personal.playlists.single.revision;
        final destination = tester.getCenter(key('playlist-drag-$to'));
        final drag = await tester.startGesture(
          tester.getCenter(key('playlist-drag-$from')),
          kind: PointerDeviceKind.mouse,
        );
        await tester.pump();
        await drag.moveBy(Offset(0, 18 * overshoot.sign));
        await tester.pump();
        await drag.moveTo(destination + Offset(0, overshoot));
        await tester.pump(const Duration(milliseconds: 280));
        await drag.up();
        await drag.removePointer();
        await until(
          () => library.snapshot.personal.playlists.single.revision > revision,
          'reorder',
        );
      }

      await move(ids.first, ids.last, 22);
      expect(
        library.snapshot.personal.playlists.single.trackIds.last,
        ids.first,
      );
      await move(ids.last, ids[1], -10);
      final order = [ids.last, ids[1], ids.first];
      expect(library.snapshot.personal.playlists.single.trackIds, order);
      await tap(key('track-menu-${order.first}'));
      await tap(find.text(s.songInformation));
      final edit = key('song-edit');
      await until(
        () =>
            edit.evaluate().isNotEmpty &&
            tester.widget<IconButton>(edit).onPressed != null,
        'load writable file',
      );
      await tap(edit);
      await tester.enterText(key('edit-tag-title'), 'Updated title');
      await tester.pumpAndSettle();
      await tap(find.text(s.coverPick));
      await esc();
      final titleField = find.descendant(
        of: key('edit-tag-title'),
        matching: find.byType(EditableText),
      );
      expect(
        tester.widget<EditableText>(titleField).controller.text,
        'Updated title',
      );
      await tap(find.text(s.tagLyrics));
      await tester.enterText(key('edit-tag-lyrics'), '[00:01.00] Sample');
      await tester.pumpAndSettle();
      await tap(key('tag-save'));
      await until(
        () =>
            song(order.first).title == 'Updated title' &&
            edit.evaluate().isNotEmpty,
        'save single tags',
      );
      await esc();
      expect(find.byType(Dialog), findsNothing);
      for (final id in order.reversed) {
        await tap(key('track-choice-$id'));
      }
      await tester.tap(key('track-${order.first}'), buttons: kSecondaryButton);
      await tester.pumpAndSettle();
      await tap(key('edit-selected-tags'));
      await until(
        () => key('edit-tag-album').evaluate().isNotEmpty,
        'open batch',
      );
      await tester.enterText(key('edit-tag-album'), 'Fixture album');
      await tester.pumpAndSettle();
      await tap(find.text(s.tagNumbering));
      await tap(key('tag-numbering'));
      await tester.enterText(key('tag-start'), '11');
      await tester.pumpAndSettle();
      await tap(find.text(s.tagPreview));
      await tap(key('tag-preview-${order.first}'));
      await esc();
      final locked = File(song(order[1]).path)
          .openSync(mode: FileMode.writeOnlyAppend);
      try {
        await tap(key('tag-save'));
        await until(
          () => find.text(s.tagPartial(1)).evaluate().isNotEmpty,
          'the locked file remains in the preview',
        );
        expect(song(order.first).trackNumber, 11);
        expect(song(order[1]).album, isNot('Fixture album'));
        expect(song(order.last).trackNumber, 13);
      } finally {
        locked.closeSync();
      }
      final completed = song(order.first).identity!.fileKey;
      await tap(key('tag-save'));
      await until(
        () =>
            order.every((id) => song(id).album == 'Fixture album') &&
            key('tag-save').evaluate().isEmpty,
        'save batch',
      );
      expect(song(order.first).identity!.fileKey, completed);
      expect(find.text(s.songsSelected(order.length)), findsOneWidget);
      await esc();
      expect(find.text(s.songsSelected(order.length)), findsNothing);
      for (final (i, id) in order.indexed) {
        final t = song(id);
        expect(t.trackNumber, 11 + i);
        expect(t.path, originals.singleWhere((o) => o.id == id).path);
        final saved = await editor.read(t.path);
        expect(saved[TagField.track], (11 + i).toString());
        if (i == 0) expect(saved[TagField.lyrics], '[00:01.00] Sample');
      }
      await tap(key('playlist-menu'));
      await tap(find.text(s.exportPlaylist));
      await tap(find.widgetWithText(FilledButton, s.exportPlaylist));
      await until(() => File(files.path).existsSync(), 'export M3U8');
      expect(readPlaylist(files.path).paths, order.map((id) => song(id).path));
      await tap(find.byTooltip(s.goBack));
      await tap(find.text(s.importPlaylist));
      await until(
        () => library.snapshot.personal.playlists.length == 2,
        'import M3U8',
      );
      await tap(key('favorites-destination'));
      for (final id in ids) {
        expect(key('track-$id').hitTestable(), findsOneWidget);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await library.retire();
      final reopened = await SqliteLibraryGateway.open(catalogPath);
      try {
        final state = await reopened.snapshot();
        expect(state.personal.liked, ids.toSet());
        expect(state.personal.playlists.map((l) => l.trackIds), [order, order]);
        expect(state.tracks.map((t) => t.album).toSet(), {'Fixture album'});
      } finally {
        await reopened.close();
      }
    },
  );
}
