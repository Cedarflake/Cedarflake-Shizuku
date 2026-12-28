// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get settingsCategories => 'Settings categories';

  @override
  String get settingsAudioShort => 'Audio';

  @override
  String get settingsAppearanceAndLyrics => 'Appearance and lyrics';

  @override
  String get settingsSyncShort => 'Sync';

  @override
  String get settingsWindowShort => 'Window';

  @override
  String get settingsGapless => 'Gapless playback';

  @override
  String get settingsEqualizerOff => 'Off';

  @override
  String get settingsAccent => 'Accent color';

  @override
  String get settingsAccentLilac => 'Lilac';

  @override
  String get settingsAccentRose => 'Rose';

  @override
  String get settingsAccentSea => 'Turquoise';

  @override
  String get settingsAccentAmber => 'Amber';

  @override
  String get settingsReduceMotion => 'Reduce motion';

  @override
  String get appName => 'Shizuku';

  @override
  String get updatesTitle => 'App updates';

  @override
  String get updateInstalled => 'Installed';

  @override
  String get updatePortable => 'Portable';

  @override
  String get updateSystem => 'Updates are managed by Windows';

  @override
  String get updateCheck => 'Check for updates';

  @override
  String get updateAutomatic => 'Check automatically';

  @override
  String get updateAutomaticHelp =>
      'Check GitHub once a day. Notify me before downloading a new version.';

  @override
  String get updateChecking => 'Checking for updates…';

  @override
  String get updateCurrent => 'You’re up to date';

  @override
  String updateAvailable(String version) {
    return 'Shizuku $version is available';
  }

  @override
  String updateDownloading(int percent) {
    return 'Downloading update · $percent%';
  }

  @override
  String updateReady(String version) {
    return '$version verified. Restart to update.';
  }

  @override
  String get updateRestarting => 'Preparing to restart…';

  @override
  String get updateDownload => 'Download';

  @override
  String get updateRestart => 'Restart and update';

  @override
  String get updateCancel => 'Cancel';

  @override
  String get updateFailed => 'The last update didn’t finish. Check again.';

  @override
  String updateDone(String version) {
    return 'Updated to $version';
  }

  @override
  String get updateNetworkError =>
      'Can’t get the update. Check your connection and retry.';

  @override
  String get updateInvalid =>
      'Update verification failed. Check for updates again.';

  @override
  String get updatePreferencesError =>
      'Couldn’t save update preferences. Try again.';

  @override
  String get updateBusy => 'Wait for the library to finish, then retry.';

  @override
  String get updateHandoffError =>
      'Couldn’t start the update. Check for updates again.';

  @override
  String get appDescription => 'Local music player';

  @override
  String get settingsAbout => 'About';

  @override
  String get settingsVersion => 'Version';

  @override
  String get openSourceLicenses => 'Open source licenses';

  @override
  String get openSourceLicensesHelp =>
      'View the software and licenses used by Shizuku';

  @override
  String get settingsPlaybackAndEffects => 'Playback and effects';

  @override
  String get settingsOutputAndSync => 'Output and sync';

  @override
  String get settingsAppearance => 'Appearance';

  @override
  String get settingsWindowAndShortcuts => 'Window and shortcuts';

  @override
  String get settingsLanguage => 'App language';

  @override
  String get settingsLanguageHelp =>
      'Song details and lyrics stay in their original language';

  @override
  String get languageSystem => 'Follow system';

  @override
  String get languageChinese => '简体中文';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageJapanese => '日本語';

  @override
  String get playbackRate => 'Playback speed';

  @override
  String get resetPlaybackRate => 'Reset speed';

  @override
  String get playbackPitch => 'Pitch at different speeds';

  @override
  String get preservePitch => 'Keep original pitch';

  @override
  String get preservePitchHelp => 'Keep the pitch steady when changing speed';

  @override
  String get followRate => 'Follow speed';

  @override
  String get followRateHelp =>
      'Raise the pitch when speeding up and lower it when slowing down';

  @override
  String get seekBack15 => 'Back 15 seconds';

  @override
  String get seekForward15 => 'Forward 15 seconds';

  @override
  String get morePlayback => 'More playback options';

  @override
  String get audioOutputDevice => 'Output device';

  @override
  String get outputAutomatic => 'Follow system';

  @override
  String get outputDisconnected => 'Disconnected';

  @override
  String get outputUnidentified =>
      'System output unknown. Select a device to calibrate wave sync.';

  @override
  String outputFallback(String name) {
    return 'Using system output · $name';
  }

  @override
  String get outputReconnect =>
      'Use system output while disconnected and switch back on reconnect';

  @override
  String get crossfadeTitle => 'Crossfade';

  @override
  String get crossfadeHelp => 'Fade in the next song as the current one ends';

  @override
  String get crossfadeDuration => 'Fade duration';

  @override
  String get crossfadePending => 'Takes effect when you pause or change tracks';

  @override
  String get loudnessMode => 'Volume normalization';

  @override
  String get loudnessHelp => 'Adjust volume using ReplayGain tags';

  @override
  String get loudnessOff => 'Off';

  @override
  String get loudnessAuto => 'Auto';

  @override
  String get loudnessTrack => 'By track';

  @override
  String get loudnessAlbum => 'By album';

  @override
  String get equalizerHelp => 'Adjust frequency bands, preamp gain and presets';

  @override
  String get r8Equalizer => 'Equalizer';

  @override
  String get r8EqEnable => 'Enable equalizer';

  @override
  String get r8EqPreset => 'Preset';

  @override
  String get r8EqFlat => 'Flat';

  @override
  String get r8EqPop => 'Pop';

  @override
  String get r8EqRock => 'Rock';

  @override
  String get r8EqElectronic => 'Electronic';

  @override
  String get r8EqClassical => 'Classical';

  @override
  String get r8EqJazz => 'Jazz';

  @override
  String get r8EqVocal => 'Vocal boost';

  @override
  String get r8EqBass => 'Bass boost';

  @override
  String get r8EqTreble => 'Treble boost';

  @override
  String get r8EqCustom => 'Custom';

  @override
  String get r8EqAdvanced => 'Advanced';

  @override
  String get r8EqPreamp => 'Preamp';

  @override
  String get r8EqRange => 'Extend range';

  @override
  String get r8EqRangeRequired =>
      'Gain exceeds ±6 dB. Range extended to ±12 dB.';

  @override
  String get r8EqAutoPreamp => 'Auto preamp';

  @override
  String r8EqCompensation(String gain) {
    return 'Current adjustment $gain dB';
  }

  @override
  String get r8EqProtect => 'Prevent clipping';

  @override
  String get r8EqByDevice => 'Remember EQ settings for each output device';

  @override
  String get r8EqSaved => 'Custom presets';

  @override
  String get r8EqSaveAs => 'Save as new preset';

  @override
  String get r8EqPresetName => 'Preset name';

  @override
  String get r8EqPresetExists => 'This name is already in use';

  @override
  String get r8EqRename => 'Rename';

  @override
  String get r8EqOverwrite => 'Overwrite with current settings';

  @override
  String get r8EqDelete => 'Delete';

  @override
  String r8EqConfirmDelete(String name) {
    return 'Delete the preset “$name”?';
  }

  @override
  String r8EqConfirmOverwrite(String name) {
    return 'Overwrite “$name” with the current settings?';
  }

  @override
  String get r8EqActions => 'Preset actions';

  @override
  String get r8EqReset => 'Reset';

  @override
  String get minimizeWindow => 'Minimize';

  @override
  String get maximizeWindow => 'Maximize';

  @override
  String get restoreWindow => 'Restore window';

  @override
  String get closeWindow => 'Close';

  @override
  String get closeFailed => 'Couldn’t close the window. Try again.';

  @override
  String get retry => 'Retry';

  @override
  String get navigation => 'Expand navigation';

  @override
  String get importFolder => 'Import folder';

  @override
  String get library => 'Library';

  @override
  String get settings => 'Settings';

  @override
  String get theme => 'App theme';

  @override
  String get themeSystem => 'Follow system';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get themeSaveFailed => 'Couldn’t save theme';

  @override
  String get waveSync => 'Wave sync';

  @override
  String get waveSyncByDevice => 'Save calibration for each device';

  @override
  String get waveBluetoothHint =>
      'Bluetooth audio may lag. Calibrate the wave to sync it with your music.';

  @override
  String get waveCalibrate => 'Calibrate';

  @override
  String get waveNoOutput => 'No output device';

  @override
  String get waveNoDelay => 'No delay';

  @override
  String waveDelay(int ms) {
    return '$ms ms delay';
  }

  @override
  String get waveDelayLabel => 'Wave delay';

  @override
  String waveMilliseconds(int ms) {
    return '$ms ms';
  }

  @override
  String get waveEarlier => '5 ms earlier';

  @override
  String get waveLater => '5 ms later';

  @override
  String get wavePreview => 'Preview beat';

  @override
  String get wavePausePreview => 'Pause preview';

  @override
  String get waveFollow => 'Tap to calibrate';

  @override
  String get waveTap => 'Tap';

  @override
  String get waveTapHint => 'Tap or press Space when you hear the beat';

  @override
  String waveProgress(int count, int total) {
    return '$count / $total';
  }

  @override
  String get waveRestart => 'Start over';

  @override
  String get waveBack => 'Fine-tune';

  @override
  String get waveReset => 'Reset';

  @override
  String get waveCancel => 'Cancel';

  @override
  String get waveSave => 'Save';

  @override
  String get waveSaveError => 'Couldn’t save. Try again.';

  @override
  String get waveMuted => 'Player muted';

  @override
  String get waveUnavailable => 'Can’t play the preview. Try again.';

  @override
  String get waveInconsistent =>
      'The taps were uneven. Try tapping along again.';

  @override
  String get musicSources => 'Music sources';

  @override
  String get songs => 'Songs';

  @override
  String get folders => 'Folders';

  @override
  String get shortSearch => 'Search';

  @override
  String albumCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count albums',
      one: '1 album',
    );
    return '$_temp0';
  }

  @override
  String artistCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count artists',
      one: '1 artist',
    );
    return '$_temp0';
  }

  @override
  String genreCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count genres',
      one: '1 genre',
    );
    return '$_temp0';
  }

  @override
  String folderCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count folders',
      one: '1 folder',
    );
    return '$_temp0';
  }

  @override
  String get albums => 'Albums';

  @override
  String get artists => 'Artists';

  @override
  String get genres => 'Genres';

  @override
  String get unknownGenre => 'Unknown genre';

  @override
  String get unknownAlbum => 'Unknown album';

  @override
  String searchFor(String category) {
    return 'Search $category';
  }

  @override
  String get filterSearch => 'Filter search results';

  @override
  String get searchLibrary => 'Entire library';

  @override
  String get searchHere => 'Current view';

  @override
  String scopedResults(String category, String scope) {
    return '$category · $scope';
  }

  @override
  String get searchResults => 'Search results';

  @override
  String get clearSearch => 'Clear search';

  @override
  String get emptySearch => 'No matches';

  @override
  String get trySearch => 'Try a different search';

  @override
  String get playAll => 'Play all';

  @override
  String get goBack => 'Back';

  @override
  String get moreFolders => 'Parent folders';

  @override
  String get subfolders => 'Subfolders';

  @override
  String get librarySort => 'Sort';

  @override
  String get orderTitle => 'Song title';

  @override
  String get orderArtist => 'Artist';

  @override
  String get orderAlbum => 'Album';

  @override
  String get orderDuration => 'Duration';

  @override
  String get orderSequence => 'Disc and track number';

  @override
  String get ascending => 'Ascending';

  @override
  String get descending => 'Descending';

  @override
  String get sortFailed => 'Couldn’t save sort order';

  @override
  String get songMissing => 'File missing from its original location';

  @override
  String get locateSource => 'Locate folder';

  @override
  String get sourceMismatch =>
      'The selected folder doesn’t match the original source';

  @override
  String get cleanMissing => 'Remove missing songs';

  @override
  String get cleanUnplayable => 'Clear unplayable songs';

  @override
  String get seeScanIssues => 'View scan issues';

  @override
  String confirmClean(String folder, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count missing songs',
      one: '1 missing song',
    );
    return 'Remove $_temp0 in “$folder” from the library?\nFiles on disk will be kept.';
  }

  @override
  String confirmCleanUnplayable(String folder, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count unplayable files',
      one: '1 unplayable file',
    );
    return 'Clear entries for $_temp0 in “$folder”?\nThe original files will be kept and checked again if they change.';
  }

  @override
  String get cleanupChanged =>
      'File status has changed. Review the list again.';

  @override
  String get libraryCancel => 'Cancel';

  @override
  String get libraryClean => 'Clean up';

  @override
  String get emptyFolder => 'No songs here yet';

  @override
  String get emptyFolderHint =>
      'This folder updates automatically when you add music';

  @override
  String get libraryOrderName => 'Name';

  @override
  String get folderRoot => 'Music sources';

  @override
  String groupCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count songs',
      one: '1 song',
    );
    return '$_temp0';
  }

  @override
  String trackCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count songs',
      one: '1 song',
    );
    return '$_temp0';
  }

  @override
  String get stoppingScan => 'Stopping scan…';

  @override
  String scanningFiles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
    );
    return 'Scanning · $_temp0';
  }

  @override
  String checkingFolder(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items checked',
      one: '1 item checked',
    );
    return 'Checking folder · $_temp0';
  }

  @override
  String reviewingIssues(int count) {
    return 'Checking again · $count left';
  }

  @override
  String get reviewDone => 'Finished checking scan issues';

  @override
  String reviewRecovered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count songs',
      one: '1 song',
    );
    return 'Added $_temp0';
  }

  @override
  String get previewOnly => 'Play sound for preview only';

  @override
  String get chooseAgain => 'Choose again';

  @override
  String get stopScan => 'Stop';

  @override
  String get scanAgain => 'Rescan';

  @override
  String get sourceActions => 'Folder actions';

  @override
  String get removeSource => 'Remove';

  @override
  String get resumeScan => 'Resume scan';

  @override
  String get scanIssues => 'Scan issues';

  @override
  String get retryAllIssues => 'Retry all';

  @override
  String get retryingIssues => 'Retrying…';

  @override
  String get retryStopped => 'Retry stopped';

  @override
  String get issueUnresolved => 'Issue persists';

  @override
  String get issueResolved => 'Resolved';

  @override
  String get noScanIssues => 'All issues from this scan are resolved';

  @override
  String get issuesRetried => 'Retry complete';

  @override
  String get retryIssuesUnavailable => 'Can’t retry right now';

  @override
  String get songInformation => 'Song info';

  @override
  String get songGenre => 'Genre';

  @override
  String get releaseYear => 'Release year';

  @override
  String get discNumber => 'Disc no.';

  @override
  String get trackNumber => 'Track no.';

  @override
  String get albumArtist => 'Album artist';

  @override
  String get fileName => 'File name';

  @override
  String get filePath => 'Path';

  @override
  String get fileFormat => 'Format';

  @override
  String get audioCodec => 'Codec';

  @override
  String get sampleRate => 'Sample rate';

  @override
  String get audioBitrate => 'Bitrate';

  @override
  String get averageBitrate => 'Average bitrate';

  @override
  String get bitDepth => 'Bit depth';

  @override
  String get audioChannels => 'Channels';

  @override
  String get fileSize => 'File size';

  @override
  String get songFileUnavailable =>
      'Can’t read the file. Showing saved details only.';

  @override
  String get scanCompleteWithIssues =>
      'Scan complete. Some files need attention.';

  @override
  String get viewScanIssues => 'View';

  @override
  String get scanIssuesUnavailable => 'Can’t show scan issues right now';

  @override
  String scanIssueCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
    );
    return '$_temp0';
  }

  @override
  String get skippedFile =>
      'Skipped a link or a file that hasn’t been downloaded';

  @override
  String get unreadableEntry => 'Can’t read the file or folder';

  @override
  String get unreadableMetadata => 'Some song details couldn’t be read';

  @override
  String get emptySourcesTitle => 'Start with a folder';

  @override
  String get emptySources =>
      'Import a folder from the sidebar to manage your music here';

  @override
  String get emptyLibrary => 'Add your favorite music';

  @override
  String get emptyLibraryHint =>
      'Import a folder from the sidebar. Your files stay where they are.';

  @override
  String get unknownArtist => 'Unknown artist';

  @override
  String get previousPage => 'Previous page';

  @override
  String get nextPage => 'Next page';

  @override
  String get overlappingSource =>
      'This folder overlaps an existing music source';

  @override
  String get folderSelectionFailed =>
      'Couldn’t select the folder. Try importing it again.';

  @override
  String get folderUnavailable => 'Can’t access folder';

  @override
  String get scanIncomplete => 'Scan incomplete';

  @override
  String get scanBusy => 'Scanning another folder';

  @override
  String get sourceLimit => 'You’ve reached the limit of 128 music sources';

  @override
  String get libraryUnavailable => 'Can’t open the library. Try again.';

  @override
  String get scanRunning => 'Scanning…';

  @override
  String get scanComplete => 'Scan complete';

  @override
  String get scanStopped => 'Scan stopped. You can resume it later.';

  @override
  String get sourceUnavailable =>
      'Can’t open this folder. Check its location or device connection and try again.';

  @override
  String get libraryInUse =>
      'Another Shizuku window is using this library. Close it and try again.';

  @override
  String get collapseNavigation => 'Collapse navigation';

  @override
  String get newerLibrarySchema =>
      'This version of Shizuku can’t open this library';

  @override
  String get scanInterrupted => 'You can resume the last unfinished scan';

  @override
  String get nowPlaying => 'Now playing';

  @override
  String get openNowPlaying => 'Open now playing';

  @override
  String get backToLibrary => 'Back';

  @override
  String get nothingPlaying => 'Nothing playing';

  @override
  String get play => 'Play';

  @override
  String get pause => 'Pause';

  @override
  String get replay => 'Replay';

  @override
  String get volume => 'Volume';

  @override
  String get mute => 'Mute';

  @override
  String get unmute => 'Unmute';

  @override
  String get done => 'Done';

  @override
  String get playbackPosition => 'Playback position';

  @override
  String get loadingTrack => 'Opening song…';

  @override
  String get stoppingPlayback => 'Stopping playback…';

  @override
  String get bufferingTrack => 'Buffering…';

  @override
  String get audioFileUnavailable => 'Can’t read file';

  @override
  String get audioInvalid => 'Can’t read file';

  @override
  String get waitingForAudioOutput => 'Waiting for an audio output device…';

  @override
  String get noAudioOutput => 'Check your audio output.';

  @override
  String get audioOutputFailed => 'Audio output unavailable';

  @override
  String get audioBackendUnavailable => 'Can’t start playback';

  @override
  String get trackActions => 'Song actions';

  @override
  String get openInFinder => 'Show in Finder';

  @override
  String get finderUnavailable => 'Can’t show in Finder';

  @override
  String get openInFiles => 'Open in file manager';

  @override
  String get filesUnavailable => 'Can’t open in file manager';

  @override
  String get openInExplorer => 'Show in File Explorer';

  @override
  String get explorerUnavailable => 'Can’t open File Explorer';

  @override
  String get copySongInfo => 'Copy song info';

  @override
  String get copySongTitle => 'Copy song title';

  @override
  String get copyArtistName => 'Copy artist name';

  @override
  String get copyAlbumName => 'Copy album name';

  @override
  String get copyUnavailable => 'Couldn’t copy';

  @override
  String get playNext => 'Play next';

  @override
  String get addToQueue => 'Add to queue';

  @override
  String get audioPlaybackFailed => 'Can’t play song';

  @override
  String get playbackQueue => 'Queue';

  @override
  String get openQueue => 'Open queue';

  @override
  String get closeQueue => 'Close queue';

  @override
  String get clearQueue => 'Clear queue';

  @override
  String get emptyQueue => 'Queue is empty';

  @override
  String get locatePlayingTrack => 'Show current song';

  @override
  String get locatePlayingFolder => 'Show current song’s folder';

  @override
  String get previousTrack => 'Previous song';

  @override
  String get nextTrack => 'Next song';

  @override
  String get shufflePlayback => 'Shuffle';

  @override
  String get repeatOff => 'Repeat off';

  @override
  String get repeatAll => 'Repeat all';

  @override
  String get repeatOne => 'Repeat one';

  @override
  String get removeFromQueue => 'Remove from queue';

  @override
  String get moveUp => 'Move up';

  @override
  String get moveDown => 'Move down';

  @override
  String get reorderTrack => 'Drag to reorder';

  @override
  String get queueUnavailable => 'Can’t load queue';

  @override
  String get queueLimitReached => 'Queue is full';

  @override
  String get loadingQueue => 'Loading queue…';

  @override
  String get viewQueue => 'View queue';

  @override
  String skippedTracks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count songs',
      one: '1 song',
    );
    return 'Skipped $_temp0';
  }

  @override
  String queueTrackCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count songs',
      one: '1 song',
    );
    return '$_temp0';
  }

  @override
  String get lyricsUnavailable => 'No lyrics';

  @override
  String get lyricsReadUnavailable => 'Can’t read lyrics';

  @override
  String get lyricsReturnToCurrent => 'Back to current line';

  @override
  String lyricsSeekTo(String time) {
    return 'Play from $time';
  }

  @override
  String get lyricsOffset => 'Lyrics offset';

  @override
  String get secondsUnit => 's';

  @override
  String get lyricsEarlier => '0.1 s earlier';

  @override
  String get lyricsLater => '0.1 s later';

  @override
  String get lyricsResetOffset => 'Reset';

  @override
  String lyricsOffsetValue(String seconds) {
    return 'Offset $seconds s';
  }

  @override
  String get lyricsOffsetSaveFailed => 'Couldn’t save offset';

  @override
  String get lyrics => 'Lyrics';

  @override
  String get home => 'Home';

  @override
  String get favorites => 'Favorites';

  @override
  String get playlists => 'Playlists';

  @override
  String get likedSongs => 'Liked songs';

  @override
  String get recentPlayed => 'Recently played';

  @override
  String get recentAdded => 'Recently added';

  @override
  String listenedTo(String time) {
    return 'Stopped at $time';
  }

  @override
  String get continueListening => 'Resume';

  @override
  String get viewAll => 'View all';

  @override
  String get noHistory => 'No listening history yet';

  @override
  String get historyHint => 'Play a song from your library to get started';

  @override
  String get listenCount => 'Play count';

  @override
  String selectSong(String song) {
    return 'Select “$song”';
  }

  @override
  String deselectSong(String song) {
    return 'Deselect “$song”';
  }

  @override
  String songsSelected(int count) {
    return '$count selected';
  }

  @override
  String get closeSelection => 'Clear selection';

  @override
  String get selectAllSongs => 'Select all';

  @override
  String get likeSong => 'Like';

  @override
  String get unlikeSong => 'Unlike';

  @override
  String get saveAlbum => 'Save album';

  @override
  String get unsaveAlbum => 'Remove from favorites';

  @override
  String get addToPlaylist => 'Add to playlist';

  @override
  String get choosePlaylist => 'Choose a playlist';

  @override
  String get newPlaylist => 'New playlist';

  @override
  String get editPlaylist => 'Edit playlist';

  @override
  String get deletePlaylist => 'Delete playlist';

  @override
  String get playlistName => 'Playlist name';

  @override
  String get playlistDescription => 'Description (optional)';

  @override
  String get playlistCreate => 'Create';

  @override
  String get saveChanges => 'Save';

  @override
  String get playlistActions => 'Playlist actions';

  @override
  String get removeFromPlaylist => 'Remove from playlist';

  @override
  String get sortByDrag => 'Drag to reorder';

  @override
  String collectionHours(int hours) {
    return '$hours hr';
  }

  @override
  String collectionHoursMinutes(int hours, int minutes) {
    return '$hours hr $minutes min';
  }

  @override
  String collectionMinutes(int minutes) {
    return '$minutes min';
  }

  @override
  String collectionMinutesSeconds(int minutes, int seconds) {
    return '$minutes min $seconds sec';
  }

  @override
  String collectionSeconds(int seconds) {
    return '$seconds sec';
  }

  @override
  String deletePlaylistConfirm(String name) {
    return 'Delete “$name”? Songs added only through this playlist will leave your library. The original files will be kept.';
  }

  @override
  String playlistAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count songs',
      one: '1 song',
    );
    return 'Added $_temp0';
  }

  @override
  String playlistDuplicates(int count, int duplicates) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count songs',
      one: '1 song',
    );
    String _temp1 = intl.Intl.pluralLogic(
      duplicates,
      locale: localeName,
      other: '$duplicates duplicates',
      one: '1 duplicate',
    );
    return 'Added $_temp0, skipped $_temp1';
  }

  @override
  String get alreadyInPlaylist => 'Already in playlist';

  @override
  String get playlistError => 'Couldn’t update playlist. Try again.';

  @override
  String get collectionError => 'Couldn’t update favorites. Try again.';

  @override
  String get listChanged => 'The list changed. Select the songs again.';

  @override
  String get noFavoriteSongs => 'No liked songs yet';

  @override
  String get noFavoriteSongsHint =>
      'Select the heart next to a song to like it';

  @override
  String get noFavoriteAlbums => 'No saved albums yet';

  @override
  String get noFavoriteAlbumsHint =>
      'Open an album and select the heart to save it';

  @override
  String get noPlaylists => 'No playlists yet';

  @override
  String get noPlaylistsHint =>
      'Create a playlist or import an M3U or M3U8 file';

  @override
  String get emptyPlaylist => 'This playlist is empty';

  @override
  String get emptyPlaylistHint => 'Choose “Add to playlist” from a song’s menu';

  @override
  String get importPlaylist => 'Import playlist';

  @override
  String get exportPlaylist => 'Export playlist';

  @override
  String get playlistExported => 'Playlist exported';

  @override
  String get relativePaths => 'Use relative paths';

  @override
  String get stoppingPlaylistImport => 'Stopping playlist import…';

  @override
  String get libraryBusy => 'The library is busy. Try again in a moment.';

  @override
  String get playlistImporting => 'Importing playlist…';

  @override
  String get playlistImportError => 'Couldn’t import playlist. Check the file.';

  @override
  String get playlistExportError =>
      'Couldn’t export playlist. Choose another location.';

  @override
  String playlistImported(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count songs',
      one: '1 song',
    );
    return 'Imported $_temp0';
  }

  @override
  String playlistUnavailable(int count) {
    return '$count unavailable';
  }

  @override
  String playlistSkipped(int count) {
    return '$count skipped';
  }

  @override
  String playlistRepeated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count duplicates',
      one: '1 duplicate',
    );
    return '$_temp0';
  }

  @override
  String get playlistOrder => 'Playlist order';

  @override
  String get coverPick => 'Pick from albums';

  @override
  String get coverChoose => 'Choose artwork';

  @override
  String get coverReset => 'Use automatic artwork';

  @override
  String get coverRemove => 'Remove';

  @override
  String get coverSaveAs => 'Save as';

  @override
  String get coverFromPlaylist => 'This playlist';

  @override
  String get allAlbums => 'All albums';

  @override
  String get noArtwork => 'No artwork available';

  @override
  String get coverLoadError =>
      'Can’t read artwork. Choose a PNG or JPEG image.';

  @override
  String get coverSaveError =>
      'Couldn’t save artwork. Choose another location.';

  @override
  String get coverSaved => 'Artwork saved';

  @override
  String get editTags => 'Edit song info';

  @override
  String get editBatch => 'Edit songs';

  @override
  String get tagTitle => 'Title';

  @override
  String get tagArtist => 'Artist';

  @override
  String get tagAlbum => 'Album';

  @override
  String get tagBasics => 'Details';

  @override
  String get tagFile => 'File info';

  @override
  String get tagLyrics => 'Lyrics';

  @override
  String get tagNumbering => 'Auto-number';

  @override
  String get tagPreview => 'Review changes';

  @override
  String get tagMixed => 'Multiple values';

  @override
  String get tagKeep => 'Keep original';

  @override
  String tagUndo(String field) {
    return 'Undo changes to $field';
  }

  @override
  String tagClear(String field) {
    return 'Clear $field';
  }

  @override
  String get tagCleared => 'Clear';

  @override
  String get tagImportLyrics => 'Import lyrics';

  @override
  String get tagClearLyrics => 'Clear lyrics';

  @override
  String get tagEmbeddedLyrics => 'Embedded lyrics';

  @override
  String get tagLyricsError => 'Can’t read lyrics. Choose an LRC or TXT file.';

  @override
  String get tagStart => 'Start at';

  @override
  String tagSaving(int current, int total) {
    return 'Saving $current of $total';
  }

  @override
  String tagSaved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count songs',
      one: '1 song',
    );
    return 'Updated $_temp0';
  }

  @override
  String tagOpening(int current, int total) {
    return 'Reading $current of $total';
  }

  @override
  String get tagUnsupported => 'Editing isn’t supported for this file';

  @override
  String get tagReadOnly => 'Read-only file';

  @override
  String get tagChanged => 'The file changed. Open it again.';

  @override
  String get tagLocked => 'File in use. Try again later.';

  @override
  String get tagTooLarge => 'File too large to edit';

  @override
  String get tagInvalid => 'Check the tags';

  @override
  String get tagFailed => 'Couldn’t save. Try again.';

  @override
  String get tagLoadFailure => 'Can’t read file';

  @override
  String tagPartial(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count songs',
      one: '1 song',
    );
    return '$_temp0 not saved';
  }

  @override
  String get tagYearHint => 'Four-digit year';

  @override
  String get tagNumberError => 'Enter a whole number from 1 to 999999';

  @override
  String get tagEmpty => 'None';

  @override
  String get tagNewCover => 'New artwork';

  @override
  String get tagArtwork => 'Artwork';

  @override
  String tagNotEditable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count songs',
      one: '1 song',
    );
    return '$_temp0 can’t be edited';
  }

  @override
  String get tagRefreshFailed =>
      'Files saved. Rescan the library to update it.';

  @override
  String get tagStopAfterCurrent => 'Stop after this song';

  @override
  String get favoriteOrder => 'Date added to favorites';

  @override
  String get tagInOrder => 'Number in playlist order';

  @override
  String get tagInList => 'Number in list order';

  @override
  String get tagUnchanged => 'Unchanged';

  @override
  String get tagSame => 'No change';

  @override
  String tagChangeCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count changes',
      one: '1 change',
    );
    return '$_temp0';
  }

  @override
  String tagPlanned(int count, int fields) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count songs',
      one: '1 song',
    );
    String _temp1 = intl.Intl.pluralLogic(
      fields,
      locale: localeName,
      other: '$fields changes',
      one: '1 change',
    );
    return '$_temp0 · $_temp1';
  }

  @override
  String get tagDone => 'Saved';

  @override
  String get tagOriginalCover => 'Original artwork';

  @override
  String tagInvalidField(String field) {
    return 'Check $field';
  }

  @override
  String tagValueTooLong(String field) {
    return '$field is too long';
  }

  @override
  String get tagSkippedOnly => 'No editable songs';

  @override
  String get tagNumberLimit => 'The last track number can’t exceed 999999';

  @override
  String get contentLoading => 'Loading…';

  @override
  String get onWindowClose => 'When closing the window';

  @override
  String get closeHelp => 'Close the window or press Alt + F4';

  @override
  String get closeAlwaysAsk => 'Ask every time';

  @override
  String get closeToTray => 'Minimize to tray';

  @override
  String get exitApplication => 'Exit app';

  @override
  String get closePromptTitle => 'Close Shizuku';

  @override
  String get rememberClose => 'Remember my choice';

  @override
  String get noSystemTray => 'System tray unavailable';

  @override
  String get trayOpen => 'Open Shizuku';

  @override
  String get trayExit => 'Exit';

  @override
  String get trayPaused => 'Paused';

  @override
  String get trayCompleted => 'Playback ended';

  @override
  String get behaviorSaveError => 'Couldn’t save settings';

  @override
  String get globalShortcuts => 'Global shortcuts';

  @override
  String get keyOccupied => 'Shortcut unavailable. Try another combination.';

  @override
  String get keyDuplicate => 'Already assigned';

  @override
  String get keyInvalid =>
      'Use Ctrl or Alt with a letter, number, arrow key or function key';

  @override
  String get keyUnset => 'Not set';

  @override
  String get globalShortcutHelp =>
      'Use these shortcuts even when another app is active';

  @override
  String get keyRecordHelp => 'Backspace to clear, Esc to cancel';

  @override
  String get globalShortcutActions => 'Shortcut actions';

  @override
  String get togglePlayback => 'Play / pause';

  @override
  String get volumeLouder => 'Volume up';

  @override
  String get volumeQuieter => 'Volume down';

  @override
  String get toggleWindow => 'Show / hide window';

  @override
  String get recordShortcut => 'Press shortcut';

  @override
  String get clearShortcuts => 'Clear all';

  @override
  String get r7CoverColor => 'Artwork colors';

  @override
  String get r7CoverColorHelp =>
      'Use artwork colors in Now playing, the mini player and full screen';

  @override
  String get r7InterfaceFont => 'Interface font';

  @override
  String get r7FontDefault => 'System default';

  @override
  String get r7FontFollow => 'Match interface';

  @override
  String get r7FontYahei => 'Microsoft YaHei';

  @override
  String get r7FontDengxian => 'DengXian';

  @override
  String get r7FontSimsun => 'SimSun';

  @override
  String get r7FontKaiti => 'KaiTi';

  @override
  String get r7LyricStyle => 'Lyrics style';

  @override
  String get r7Font => 'Font';

  @override
  String get r7FontSize => 'Size';

  @override
  String get r7FontWeight => 'Weight';

  @override
  String get r7LineSpacing => 'Line spacing';

  @override
  String get r7Alignment => 'Alignment';

  @override
  String get r7AlignLeft => 'Align left';

  @override
  String get r7AlignCenter => 'Center';

  @override
  String get r7AlignRight => 'Align right';

  @override
  String get r7PreviewBefore => 'I turn back to that page';

  @override
  String get r7PreviewActive =>
      'The tide still hasn’t gone out on the sea you drew on the back of the postcard';

  @override
  String get r7PreviewAfter => 'I try to fold it along the dotted line';

  @override
  String get r7ResetLyricStyle => 'Reset';

  @override
  String get r7AppearanceSaveFailed => 'Couldn’t save appearance settings';

  @override
  String get r7MiniPlayer => 'Mini player';

  @override
  String get r7Fullscreen => 'Full screen';

  @override
  String get r7ExitFullscreen => 'Exit full screen';

  @override
  String get r7ShowVolume => 'Adjust volume';

  @override
  String get r7ShowTransport => 'Back to playback controls';

  @override
  String get r7PinMini => 'Always on top';

  @override
  String get r7UnpinMini => 'Stop keeping on top';

  @override
  String get previousAlbum => 'Previous album';

  @override
  String get nextAlbum => 'Next album';

  @override
  String get showAlbumGrid => 'Show covers only';

  @override
  String get showAlbumShelf => 'Show vinyl display';

  @override
  String get albumTracks => 'Album tracks';

  @override
  String get savedAlbums => 'Saved albums';

  @override
  String get favoriteActions => 'Favorite actions';

  @override
  String get openAlbum => 'View album';

  @override
  String get openGenre => 'View genre';

  @override
  String get chooseGenre => 'Choose genre';
}
