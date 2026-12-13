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
        genre: 'Pop',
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
        LibrarySection.songs,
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

  test('credits stay distinct, multi-tag songs do not duplicate, and multi-word search crosses fields', () {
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
    final search = const LibraryQuery(
      LibrarySection.folders,
      title,
      search: '星 Nao',
    ).evaluate(catalog);
    expect(search.songs.single.id, 2);
  });
}
