import '../../../l10n/app_localizations.dart';
import '../domain/song_tags.dart';

String tagLabel(AppLocalizations s, TagField field) => switch (field) {
  TagField.title => s.tagTitle,
  TagField.artist => s.tagArtist,
  TagField.albumArtist => s.albumArtist,
  TagField.album => s.tagAlbum,
  TagField.year => s.releaseYear,
  TagField.genre => s.songGenre,
  TagField.track => s.trackNumber,
  TagField.disc => s.discNumber,
  TagField.lyrics => s.tagLyrics,
};

String tagError(AppLocalizations s, TagFailure failure) => switch (failure) {
  TagFailure.unsupported => s.tagUnsupported,
  TagFailure.unavailable => s.tagLoadFailure,
  TagFailure.readOnly => s.tagReadOnly,
  TagFailure.changed => s.tagChanged,
  TagFailure.busy => s.tagLocked,
  TagFailure.tooLarge => s.tagTooLarge,
  TagFailure.invalid => s.tagInvalid,
  TagFailure.write => s.tagFailed,
};
