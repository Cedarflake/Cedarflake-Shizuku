import 'package:cedarflake_shizuku/features/library/domain/library_browse.dart';
import 'package:cedarflake_shizuku/features/library/domain/library_snapshot.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const title = (order: TrackOrder.title, descending: false);
  const catalog = LibrarySnapshot(
    sources: [
      SourceSummary(id: 1, path: r'C:\Music', state: SourceScanState.complete),
    ],
    tracks: [
      TrackSummary(
        id: 1,
        sourceId: 1,
        path: r'C:\Music\A\Live\a.flac',
        title: 'Horizon',
        artist: 'Mina; Nao; MINA',
        album: 'Concert',
        genre: 'House; Pop',
        discNumber: 2,
        trackNumber: 1,
      ),
      TrackSummary(
        id: 2,
        sourceId: 1,
        path: r'C:\Music\A\Live\b.flac',
        title: '星空',
        artist: 'Nao',
        album: 'Concert',
        albumArtist: 'Ensemble',
        genre: 'Pop; Other',
        discNumber: 1,
        trackNumber: 8,
      ),
      TrackSummary(
        id: 3,
        sourceId: 1,
        path: r'C:\Music\AA\c.flac',
        title: 'Horizon',
        artist: 'AC/DC',
        album: 'Concert',
      ),
    ],
  );

  test(
    'folder boundaries and intermediate search results survive similar names',
    () {
      final branch = LibraryQuery(
        LibrarySection.folders,
        title,
        group: folderKey(1, r'C:\Music\A'),
      ).evaluate(catalog);
      expect(branch.songs, isEmpty);
      expect(branch.groups.single.title, 'Live');
      expect(branch.descendants.map((t) => t.id), [1, 2]);
      final search = const LibraryQuery(
        LibrarySection.folders,
        title,
        search: 'a',
      ).evaluate(catalog);
      expect(
        search.groups
            .where((g) => g.key.section == LibrarySection.folders)
            .map((g) => g.title),
        ['A', 'AA'],
      );
    },
  );

  test(
    'folder covers follow catalog order across roots, children and search',
    () {
      TrackSummary song(int id, String folder, String? cover, [String? key]) =>
          TrackSummary(
            id: id,
            sourceId: 1,
            path: 'C:\\Music\\$folder\\$id.flac',
            title: 'Song $id',
            artworkPath: cover,
            artworkKey: key,
          );

      final library = LibrarySnapshot(
        sources: const [
          SourceSummary(
            id: 1,
            path: r'C:\Music',
            state: SourceScanState.complete,
          ),
          SourceSummary(
            id: 2,
            path: r'D:\Backup',
            state: SourceScanState.unavailable,
          ),
          SourceSummary(
            id: 3,
            path: r'E:\Empty',
            state: SourceScanState.complete,
          ),
        ],
        tracks: [
          song(1, r'Jazz\Live', 'first.png', 'album'),
          song(2, r'Jazz\Live', 'copy.png', 'album'),
          song(3, r'Jazz\Live', 'second.png'),
          song(4, r'Jazz\Studio', 'second.png'),
          song(5, r'Jazz\Studio', 'third.png'),
          song(6, r'Jazz\Live', 'fourth.png'),
          song(7, 'Jazz', 'fifth.png'),
          song(8, 'Other', null),
        ],
      );
      const order = (order: TrackOrder.title, descending: true);
      List<LibraryGroup> folders({CollectionKey? parent, String search = ''}) =>
          LibraryQuery(
            LibrarySection.folders,
            order,
            group: parent,
            search: search,
          ).evaluate(library).groups;
      final roots = folders();
      expect(roots.map((g) => g.title), ['Music', 'Empty', 'Backup']);
      final root = roots.first;
      expect(root.hasDirectSongs, isFalse);
      expect(root.hasSubfolders, isTrue);
      expect(roots[1].folderCovers, isEmpty);
      expect(roots[1].unavailable, isFalse);
      expect(roots.last.unavailable, isTrue);
      final children = folders(parent: root.key);
      expect(children.map((g) => g.title), ['Other', 'Jazz']);
      expect(children.first.hasDirectSongs, isTrue);
      expect(children.first.hasSubfolders, isFalse);
      expect(children.first.folderCovers, isEmpty);
      final jazz = children.last;
      final match = folders(search: 'jazz').single;
      expect(match.key, jazz.key);
      for (final group in [root, jazz, match]) {
        expect(group.folderCovers, [
          'first.png',
          'second.png',
          'third.png',
          'fourth.png',
        ]);
      }
      for (final group in [jazz, match]) {
        expect(group.hasDirectSongs, isTrue);
        expect(group.hasSubfolders, isTrue);
      }
    },
  );

  test(
    'a multi-disc album uses directory identity and disc before track number',
    () {
      final albums = const LibraryQuery(
        LibrarySection.albums,
        title,
      ).evaluate(catalog).groups;
      expect(albums, hasLength(2));
      final selected = albums.singleWhere((g) => g.count == 2);
      final detail = LibraryQuery(LibrarySection.albums, (
        order: TrackOrder.sequence,
        descending: false,
      ), group: selected.key).evaluate(catalog);
      expect(detail.songs.map((t) => t.id), [2, 1]);
    },
  );

  test('credits stay distinct and multi-tag songs do not duplicate', () {
    final artists = const LibraryQuery(
      LibrarySection.artists,
      title,
    ).evaluate(catalog).groups;
    expect(
      {for (final g in artists) g.title: g.count},
      {'AC/DC': 1, 'Mina': 1, 'Nao': 2},
    );
    final genres = const LibraryQuery(
      LibrarySection.genres,
      title,
    ).evaluate(catalog).groups;
    expect(genres.singleWhere((g) => g.title == 'Pop').count, 2);
  });

  test('search matches every term in a single name of the selected type', () {
    LibraryResults find(LibrarySection type, String text) =>
        LibraryQuery(type, title, search: text).evaluate(catalog);

    final titles = find(LibrarySection.songs, '星 空');
    expect(titles.songs.single.id, 2);
    expect(titles.groups, isEmpty);
    for (final query in [
      '星 Nao',
      'Nao',
      'Concert',
      'Ensemble',
      'the',
      'b.flac',
    ]) {
      expect(find(LibrarySection.songs, query).empty, isTrue, reason: query);
    }
    expect(find(LibrarySection.genres, 'the').groups.single.title, 'Other');
    expect(find(LibrarySection.artists, 'Mina Nao').empty, isTrue);
    for (final type in LibrarySection.values.where(
      (t) => t != LibrarySection.songs,
    )) {
      expect(find(type, 'Horizon').empty, isTrue, reason: type.name);
    }
  });

  test('single-type search respects the source, folder boundary and collection identity', () {
    final scope = folderKey(1, r'C:\Music\A');
    LibraryResults find(
      LibrarySection type,
      String text, {
      CollectionKey? within,
      CollectionKey? open,
    }) => LibraryQuery(
      type,
      title,
      search: text,
      scope: within,
      group: open,
    ).evaluate(catalog);
    expect(
      find(LibrarySection.songs, 'horizon', within: scope).songs.single.id,
      1,
    );
    expect(find(LibrarySection.folders, 'a', within: scope).groups, isEmpty);
    final live = find(LibrarySection.folders, 'live', within: scope);
    expect(live.groups.single.title, 'Live');
    expect(live.songs, isEmpty);
    final album = find(
      LibrarySection.albums,
      'con',
      within: scope,
    ).groups.single;
    expect(album.count, 2);
    expect(
      find(LibrarySection.songs, 'horizon', within: album.key).songs.single.id,
      1,
    );
    final artist = find(LibrarySection.artists, 'MINA').groups.single;
    final genre = find(
      LibrarySection.genres,
      'pop',
      within: artist.key,
    ).groups.single;
    expect(genre.count, 1);
    expect(
      find(
        LibrarySection.genres,
        'pop',
        within: artist.key,
        open: genre.key,
      ).songs.single.id,
      1,
    );
  });
}
