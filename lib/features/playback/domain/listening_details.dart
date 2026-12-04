import 'dart:typed_data';

class ListeningDetails {
  const ListeningDetails({
    this.title,
    this.artist,
    this.album,
    this.artwork,
    this.lyrics,
    this.lyricsUnavailable = false,
  });
  final String? title;
  final String? artist;
  final String? album;
  final Uint8List? artwork;
  final String? lyrics;
  final bool lyricsUnavailable;
}
