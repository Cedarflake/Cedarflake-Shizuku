import 'dart:async';
import 'dart:typed_data';

import 'package:cedarflake_shizuku/features/library/application/ports/collection_store.dart';
import 'package:cedarflake_shizuku/features/library/application/ports/personal_files.dart';
import 'package:cedarflake_shizuku/features/library/domain/library_snapshot.dart';
import 'package:cedarflake_shizuku/features/library/domain/personal_library.dart';

import 'browser_fixture.dart';

class PlaylistFilesFixture implements PersonalFiles {
  int choices = 0;
  Completer<String?>? prompt;

  @override
  Future<String?> choosePlaylist() async {
    choices++;
    return prompt?.future ?? 'list-$choices.m3u8';
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class PlaylistCatalogFixture extends BrowserGateway implements CollectionStore {
  PlaylistCatalogFixture([super.value = const LibrarySnapshot()]);

  Completer<void>? stopping;
  int playlistStops = 0;
  final imports = <Completer<PlaylistImport>>[];
  final changesRequested = <CollectionChange>[];
  final externalKeys = <String, String>{};

  @override
  Future<String?> playlistFileKey(String path) async => externalKeys[path];

  @override
  Future<PlaylistImport> importPlaylist(String path) {
    final job = Completer<PlaylistImport>();
    imports.add(job);
    return job.future;
  }

  @override
  Future<void> stopPlaylistImport() async {
    playlistStops++;
    await stopping?.future;
  }

  @override
  Future<int> changeCollection(CollectionChange change) async {
    changesRequested.add(change);
    return 1;
  }

  @override
  Future<Uint8List?> playlistCover(int id, int revision) async => null;
}
