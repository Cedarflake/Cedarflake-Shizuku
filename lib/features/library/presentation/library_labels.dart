import '../../../l10n/app_localizations.dart';
import '../domain/library_browse.dart';

String sectionName(AppLocalizations s, LibrarySection section) =>
    switch (section) {
      LibrarySection.songs => s.songs,
      LibrarySection.albums => s.albums,
      LibrarySection.artists => s.artists,
      LibrarySection.genres => s.genres,
      LibrarySection.folders => s.folders,
    };

String groupName(AppLocalizations s, LibraryGroup group) =>
    group.title ??
    switch (group.key.section) {
      LibrarySection.albums => s.unknownAlbum,
      LibrarySection.genres => s.unknownGenre,
      _ => s.unknownArtist,
    };

String collectionDuration(AppLocalizations s, Duration time) {
  final hours = time.inHours;
  final minutes = time.inMinutes % Duration.minutesPerHour;
  final seconds = time.inSeconds % Duration.secondsPerMinute;
  if (hours > 0) {
    return minutes == 0
        ? s.collectionHours(hours)
        : s.collectionHoursMinutes(hours, minutes);
  }
  if (minutes == 0) return s.collectionSeconds(seconds);
  return seconds == 0
      ? s.collectionMinutes(minutes)
      : s.collectionMinutesSeconds(minutes, seconds);
}
