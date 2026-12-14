import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('zh')];

  /// No description provided for @appName.
  ///
  /// In zh, this message translates to:
  /// **'Shizuku'**
  String get appName;

  /// No description provided for @appDescription.
  ///
  /// In zh, this message translates to:
  /// **'本地音乐播放器'**
  String get appDescription;

  /// No description provided for @settingsAbout.
  ///
  /// In zh, this message translates to:
  /// **'关于'**
  String get settingsAbout;

  /// No description provided for @settingsVersion.
  ///
  /// In zh, this message translates to:
  /// **'版本'**
  String get settingsVersion;

  /// No description provided for @openSourceLicenses.
  ///
  /// In zh, this message translates to:
  /// **'开源许可'**
  String get openSourceLicenses;

  /// No description provided for @openSourceLicensesHelp.
  ///
  /// In zh, this message translates to:
  /// **'查看 Shizuku 使用的开源软件与许可'**
  String get openSourceLicensesHelp;

  /// No description provided for @personalization.
  ///
  /// In zh, this message translates to:
  /// **'个性化'**
  String get personalization;

  /// No description provided for @playbackSettings.
  ///
  /// In zh, this message translates to:
  /// **'播放'**
  String get playbackSettings;

  /// No description provided for @themeHelp.
  ///
  /// In zh, this message translates to:
  /// **'选择明暗外观，主题色跟随 Windows'**
  String get themeHelp;

  /// No description provided for @minimizeWindow.
  ///
  /// In zh, this message translates to:
  /// **'最小化'**
  String get minimizeWindow;

  /// No description provided for @maximizeWindow.
  ///
  /// In zh, this message translates to:
  /// **'最大化'**
  String get maximizeWindow;

  /// No description provided for @restoreWindow.
  ///
  /// In zh, this message translates to:
  /// **'还原窗口'**
  String get restoreWindow;

  /// No description provided for @closeWindow.
  ///
  /// In zh, this message translates to:
  /// **'关闭'**
  String get closeWindow;

  /// No description provided for @closeFailed.
  ///
  /// In zh, this message translates to:
  /// **'暂时无法关闭窗口，请重试'**
  String get closeFailed;

  /// No description provided for @retry.
  ///
  /// In zh, this message translates to:
  /// **'重试'**
  String get retry;

  /// No description provided for @navigation.
  ///
  /// In zh, this message translates to:
  /// **'展开导航'**
  String get navigation;

  /// No description provided for @importFolder.
  ///
  /// In zh, this message translates to:
  /// **'导入文件夹'**
  String get importFolder;

  /// No description provided for @library.
  ///
  /// In zh, this message translates to:
  /// **'音乐库'**
  String get library;

  /// No description provided for @settings.
  ///
  /// In zh, this message translates to:
  /// **'设置'**
  String get settings;

  /// No description provided for @theme.
  ///
  /// In zh, this message translates to:
  /// **'应用主题'**
  String get theme;

  /// No description provided for @themeSystem.
  ///
  /// In zh, this message translates to:
  /// **'跟随系统'**
  String get themeSystem;

  /// No description provided for @themeLight.
  ///
  /// In zh, this message translates to:
  /// **'浅色'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In zh, this message translates to:
  /// **'深色'**
  String get themeDark;

  /// No description provided for @themeSaveFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法保存主题'**
  String get themeSaveFailed;

  /// No description provided for @waveSync.
  ///
  /// In zh, this message translates to:
  /// **'波浪同步'**
  String get waveSync;

  /// No description provided for @waveBluetoothHint.
  ///
  /// In zh, this message translates to:
  /// **'蓝牙耳机可能有延迟，校准后波浪与音乐更同步'**
  String get waveBluetoothHint;

  /// No description provided for @waveCalibrate.
  ///
  /// In zh, this message translates to:
  /// **'去校准'**
  String get waveCalibrate;

  /// No description provided for @waveNoOutput.
  ///
  /// In zh, this message translates to:
  /// **'暂无输出设备'**
  String get waveNoOutput;

  /// No description provided for @waveNoDelay.
  ///
  /// In zh, this message translates to:
  /// **'无延迟补偿'**
  String get waveNoDelay;

  /// No description provided for @waveDelay.
  ///
  /// In zh, this message translates to:
  /// **'延后 {ms} ms'**
  String waveDelay(int ms);

  /// No description provided for @waveDelayLabel.
  ///
  /// In zh, this message translates to:
  /// **'波浪延后'**
  String get waveDelayLabel;

  /// No description provided for @waveMilliseconds.
  ///
  /// In zh, this message translates to:
  /// **'{ms} ms'**
  String waveMilliseconds(int ms);

  /// No description provided for @waveEarlier.
  ///
  /// In zh, this message translates to:
  /// **'提前 5 毫秒'**
  String get waveEarlier;

  /// No description provided for @waveLater.
  ///
  /// In zh, this message translates to:
  /// **'延后 5 毫秒'**
  String get waveLater;

  /// No description provided for @wavePreview.
  ///
  /// In zh, this message translates to:
  /// **'试听节拍'**
  String get wavePreview;

  /// No description provided for @wavePausePreview.
  ///
  /// In zh, this message translates to:
  /// **'暂停试听'**
  String get wavePausePreview;

  /// No description provided for @waveFollow.
  ///
  /// In zh, this message translates to:
  /// **'跟拍校准'**
  String get waveFollow;

  /// No description provided for @waveTap.
  ///
  /// In zh, this message translates to:
  /// **'跟拍'**
  String get waveTap;

  /// No description provided for @waveTapHint.
  ///
  /// In zh, this message translates to:
  /// **'听到鼓点时点击，或按空格键'**
  String get waveTapHint;

  /// No description provided for @waveProgress.
  ///
  /// In zh, this message translates to:
  /// **'{count} / {total}'**
  String waveProgress(int count, int total);

  /// No description provided for @waveRestart.
  ///
  /// In zh, this message translates to:
  /// **'重新开始'**
  String get waveRestart;

  /// No description provided for @waveBack.
  ///
  /// In zh, this message translates to:
  /// **'返回微调'**
  String get waveBack;

  /// No description provided for @waveReset.
  ///
  /// In zh, this message translates to:
  /// **'重置'**
  String get waveReset;

  /// No description provided for @waveCancel.
  ///
  /// In zh, this message translates to:
  /// **'取消'**
  String get waveCancel;

  /// No description provided for @waveSave.
  ///
  /// In zh, this message translates to:
  /// **'保存'**
  String get waveSave;

  /// No description provided for @waveSaveError.
  ///
  /// In zh, this message translates to:
  /// **'无法保存，请重试'**
  String get waveSaveError;

  /// No description provided for @waveMuted.
  ///
  /// In zh, this message translates to:
  /// **'播放器已静音'**
  String get waveMuted;

  /// No description provided for @waveUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'无法试听，请重试'**
  String get waveUnavailable;

  /// No description provided for @waveInconsistent.
  ///
  /// In zh, this message translates to:
  /// **'节拍不稳定，请再跟拍一次'**
  String get waveInconsistent;

  /// No description provided for @musicSources.
  ///
  /// In zh, this message translates to:
  /// **'音乐来源'**
  String get musicSources;

  /// No description provided for @songs.
  ///
  /// In zh, this message translates to:
  /// **'歌曲'**
  String get songs;

  /// No description provided for @folders.
  ///
  /// In zh, this message translates to:
  /// **'文件夹'**
  String get folders;

  /// No description provided for @shortSearch.
  ///
  /// In zh, this message translates to:
  /// **'搜索'**
  String get shortSearch;

  /// No description provided for @albumCount.
  ///
  /// In zh, this message translates to:
  /// **'{count} 张'**
  String albumCount(int count);

  /// No description provided for @artistCount.
  ///
  /// In zh, this message translates to:
  /// **'{count} 位'**
  String artistCount(int count);

  /// No description provided for @genreCount.
  ///
  /// In zh, this message translates to:
  /// **'{count} 种'**
  String genreCount(int count);

  /// No description provided for @folderCount.
  ///
  /// In zh, this message translates to:
  /// **'{count} 个文件夹'**
  String folderCount(int count);

  /// No description provided for @albums.
  ///
  /// In zh, this message translates to:
  /// **'专辑'**
  String get albums;

  /// No description provided for @artists.
  ///
  /// In zh, this message translates to:
  /// **'艺人'**
  String get artists;

  /// No description provided for @genres.
  ///
  /// In zh, this message translates to:
  /// **'流派'**
  String get genres;

  /// No description provided for @unknownGenre.
  ///
  /// In zh, this message translates to:
  /// **'未知流派'**
  String get unknownGenre;

  /// No description provided for @unknownAlbum.
  ///
  /// In zh, this message translates to:
  /// **'未知专辑'**
  String get unknownAlbum;

  /// No description provided for @searchFor.
  ///
  /// In zh, this message translates to:
  /// **'搜索{category}'**
  String searchFor(String category);

  /// No description provided for @filterSearch.
  ///
  /// In zh, this message translates to:
  /// **'筛选搜索结果'**
  String get filterSearch;

  /// No description provided for @searchLibrary.
  ///
  /// In zh, this message translates to:
  /// **'全库'**
  String get searchLibrary;

  /// No description provided for @searchHere.
  ///
  /// In zh, this message translates to:
  /// **'当前范围'**
  String get searchHere;

  /// No description provided for @scopedResults.
  ///
  /// In zh, this message translates to:
  /// **'{category} · {scope}'**
  String scopedResults(String category, String scope);

  /// No description provided for @searchResults.
  ///
  /// In zh, this message translates to:
  /// **'搜索结果'**
  String get searchResults;

  /// No description provided for @clearSearch.
  ///
  /// In zh, this message translates to:
  /// **'清除搜索'**
  String get clearSearch;

  /// No description provided for @emptySearch.
  ///
  /// In zh, this message translates to:
  /// **'没有匹配的结果'**
  String get emptySearch;

  /// No description provided for @trySearch.
  ///
  /// In zh, this message translates to:
  /// **'换个关键词试试'**
  String get trySearch;

  /// No description provided for @playAll.
  ///
  /// In zh, this message translates to:
  /// **'全部播放'**
  String get playAll;

  /// No description provided for @goBack.
  ///
  /// In zh, this message translates to:
  /// **'返回'**
  String get goBack;

  /// No description provided for @moreFolders.
  ///
  /// In zh, this message translates to:
  /// **'上级文件夹'**
  String get moreFolders;

  /// No description provided for @subfolders.
  ///
  /// In zh, this message translates to:
  /// **'子文件夹'**
  String get subfolders;

  /// No description provided for @librarySort.
  ///
  /// In zh, this message translates to:
  /// **'排序'**
  String get librarySort;

  /// No description provided for @orderTitle.
  ///
  /// In zh, this message translates to:
  /// **'歌曲名'**
  String get orderTitle;

  /// No description provided for @orderArtist.
  ///
  /// In zh, this message translates to:
  /// **'艺人'**
  String get orderArtist;

  /// No description provided for @orderAlbum.
  ///
  /// In zh, this message translates to:
  /// **'专辑'**
  String get orderAlbum;

  /// No description provided for @orderDuration.
  ///
  /// In zh, this message translates to:
  /// **'时长'**
  String get orderDuration;

  /// No description provided for @orderSequence.
  ///
  /// In zh, this message translates to:
  /// **'碟号与曲序'**
  String get orderSequence;

  /// No description provided for @ascending.
  ///
  /// In zh, this message translates to:
  /// **'升序'**
  String get ascending;

  /// No description provided for @descending.
  ///
  /// In zh, this message translates to:
  /// **'降序'**
  String get descending;

  /// No description provided for @sortFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法保存排序'**
  String get sortFailed;

  /// No description provided for @songMissing.
  ///
  /// In zh, this message translates to:
  /// **'文件不在原位置'**
  String get songMissing;

  /// No description provided for @locateSource.
  ///
  /// In zh, this message translates to:
  /// **'重新定位'**
  String get locateSource;

  /// No description provided for @sourceMismatch.
  ///
  /// In zh, this message translates to:
  /// **'所选文件夹与原音乐来源不匹配'**
  String get sourceMismatch;

  /// No description provided for @cleanMissing.
  ///
  /// In zh, this message translates to:
  /// **'清理失联歌曲'**
  String get cleanMissing;

  /// No description provided for @cleanUnplayable.
  ///
  /// In zh, this message translates to:
  /// **'清理无法播放的歌曲'**
  String get cleanUnplayable;

  /// No description provided for @seeScanIssues.
  ///
  /// In zh, this message translates to:
  /// **'查看扫描问题'**
  String get seeScanIssues;

  /// No description provided for @confirmClean.
  ///
  /// In zh, this message translates to:
  /// **'从音乐库移除「{folder}」中 {count} 首失联歌曲？\n磁盘上的文件会保留。'**
  String confirmClean(String folder, int count);

  /// No description provided for @confirmCleanUnplayable.
  ///
  /// In zh, this message translates to:
  /// **'清理「{folder}」中 {count} 个无法播放文件的记录？\n原文件会保留，文件变化后会重新检查。'**
  String confirmCleanUnplayable(String folder, int count);

  /// No description provided for @cleanupChanged.
  ///
  /// In zh, this message translates to:
  /// **'文件状态已变化，请重新查看'**
  String get cleanupChanged;

  /// No description provided for @libraryCancel.
  ///
  /// In zh, this message translates to:
  /// **'取消'**
  String get libraryCancel;

  /// No description provided for @libraryClean.
  ///
  /// In zh, this message translates to:
  /// **'清理'**
  String get libraryClean;

  /// No description provided for @emptyFolder.
  ///
  /// In zh, this message translates to:
  /// **'这里还没有歌曲'**
  String get emptyFolder;

  /// No description provided for @emptyFolderHint.
  ///
  /// In zh, this message translates to:
  /// **'添加歌曲后会自动更新'**
  String get emptyFolderHint;

  /// No description provided for @libraryOrderName.
  ///
  /// In zh, this message translates to:
  /// **'名称'**
  String get libraryOrderName;

  /// No description provided for @folderRoot.
  ///
  /// In zh, this message translates to:
  /// **'音乐来源'**
  String get folderRoot;

  /// No description provided for @groupCount.
  ///
  /// In zh, this message translates to:
  /// **'{count} 首'**
  String groupCount(int count);

  /// No description provided for @trackCount.
  ///
  /// In zh, this message translates to:
  /// **'{count} 首歌曲'**
  String trackCount(int count);

  /// No description provided for @stoppingScan.
  ///
  /// In zh, this message translates to:
  /// **'正在停止扫描'**
  String get stoppingScan;

  /// No description provided for @scanningFiles.
  ///
  /// In zh, this message translates to:
  /// **'正在扫描 · {count} 项'**
  String scanningFiles(int count);

  /// No description provided for @reviewingIssues.
  ///
  /// In zh, this message translates to:
  /// **'正在复查，还剩 {count} 项'**
  String reviewingIssues(int count);

  /// No description provided for @reviewDone.
  ///
  /// In zh, this message translates to:
  /// **'扫描问题已复查'**
  String get reviewDone;

  /// No description provided for @reviewRecovered.
  ///
  /// In zh, this message translates to:
  /// **'已补入 {count} 首歌曲'**
  String reviewRecovered(int count);

  /// No description provided for @previewOnly.
  ///
  /// In zh, this message translates to:
  /// **'仅试听时发声'**
  String get previewOnly;

  /// No description provided for @chooseAgain.
  ///
  /// In zh, this message translates to:
  /// **'重新选择'**
  String get chooseAgain;

  /// No description provided for @stopScan.
  ///
  /// In zh, this message translates to:
  /// **'停止'**
  String get stopScan;

  /// No description provided for @scanAgain.
  ///
  /// In zh, this message translates to:
  /// **'重新扫描'**
  String get scanAgain;

  /// No description provided for @sourceActions.
  ///
  /// In zh, this message translates to:
  /// **'文件夹操作'**
  String get sourceActions;

  /// No description provided for @removeSource.
  ///
  /// In zh, this message translates to:
  /// **'移除'**
  String get removeSource;

  /// No description provided for @resumeScan.
  ///
  /// In zh, this message translates to:
  /// **'继续扫描'**
  String get resumeScan;

  /// No description provided for @scanIssues.
  ///
  /// In zh, this message translates to:
  /// **'扫描问题'**
  String get scanIssues;

  /// No description provided for @retryAllIssues.
  ///
  /// In zh, this message translates to:
  /// **'全部重试'**
  String get retryAllIssues;

  /// No description provided for @retryingIssues.
  ///
  /// In zh, this message translates to:
  /// **'正在重试'**
  String get retryingIssues;

  /// No description provided for @retryStopped.
  ///
  /// In zh, this message translates to:
  /// **'已停止重试'**
  String get retryStopped;

  /// No description provided for @issueUnresolved.
  ///
  /// In zh, this message translates to:
  /// **'问题仍然存在'**
  String get issueUnresolved;

  /// No description provided for @issueResolved.
  ///
  /// In zh, this message translates to:
  /// **'已解决'**
  String get issueResolved;

  /// No description provided for @noScanIssues.
  ///
  /// In zh, this message translates to:
  /// **'本次扫描的问题已全部解决'**
  String get noScanIssues;

  /// No description provided for @issuesRetried.
  ///
  /// In zh, this message translates to:
  /// **'已重试'**
  String get issuesRetried;

  /// No description provided for @retryIssuesUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'暂时无法重试'**
  String get retryIssuesUnavailable;

  /// No description provided for @songInformation.
  ///
  /// In zh, this message translates to:
  /// **'歌曲信息'**
  String get songInformation;

  /// No description provided for @songGenre.
  ///
  /// In zh, this message translates to:
  /// **'流派'**
  String get songGenre;

  /// No description provided for @releaseYear.
  ///
  /// In zh, this message translates to:
  /// **'发行年份'**
  String get releaseYear;

  /// No description provided for @discNumber.
  ///
  /// In zh, this message translates to:
  /// **'碟号'**
  String get discNumber;

  /// No description provided for @trackNumber.
  ///
  /// In zh, this message translates to:
  /// **'曲序'**
  String get trackNumber;

  /// No description provided for @albumArtist.
  ///
  /// In zh, this message translates to:
  /// **'专辑艺人'**
  String get albumArtist;

  /// No description provided for @fileName.
  ///
  /// In zh, this message translates to:
  /// **'文件名'**
  String get fileName;

  /// No description provided for @filePath.
  ///
  /// In zh, this message translates to:
  /// **'路径'**
  String get filePath;

  /// No description provided for @fileFormat.
  ///
  /// In zh, this message translates to:
  /// **'格式'**
  String get fileFormat;

  /// No description provided for @audioCodec.
  ///
  /// In zh, this message translates to:
  /// **'编码'**
  String get audioCodec;

  /// No description provided for @sampleRate.
  ///
  /// In zh, this message translates to:
  /// **'采样率'**
  String get sampleRate;

  /// No description provided for @audioBitrate.
  ///
  /// In zh, this message translates to:
  /// **'比特率'**
  String get audioBitrate;

  /// No description provided for @averageBitrate.
  ///
  /// In zh, this message translates to:
  /// **'平均比特率'**
  String get averageBitrate;

  /// No description provided for @bitDepth.
  ///
  /// In zh, this message translates to:
  /// **'位深'**
  String get bitDepth;

  /// No description provided for @audioChannels.
  ///
  /// In zh, this message translates to:
  /// **'声道数'**
  String get audioChannels;

  /// No description provided for @fileSize.
  ///
  /// In zh, this message translates to:
  /// **'文件大小'**
  String get fileSize;

  /// No description provided for @songFileUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'无法读取文件，仅显示已有信息'**
  String get songFileUnavailable;

  /// No description provided for @scanCompleteWithIssues.
  ///
  /// In zh, this message translates to:
  /// **'扫描完成，部分文件需检查'**
  String get scanCompleteWithIssues;

  /// No description provided for @viewScanIssues.
  ///
  /// In zh, this message translates to:
  /// **'查看'**
  String get viewScanIssues;

  /// No description provided for @scanIssuesUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'暂时无法查看扫描问题'**
  String get scanIssuesUnavailable;

  /// No description provided for @scanIssueCount.
  ///
  /// In zh, this message translates to:
  /// **'{count} 项'**
  String scanIssueCount(int count);

  /// No description provided for @skippedFile.
  ///
  /// In zh, this message translates to:
  /// **'已跳过链接或尚未下载的文件'**
  String get skippedFile;

  /// No description provided for @unreadableEntry.
  ///
  /// In zh, this message translates to:
  /// **'无法读取文件或文件夹'**
  String get unreadableEntry;

  /// No description provided for @unreadableMetadata.
  ///
  /// In zh, this message translates to:
  /// **'无法完整读取歌曲信息'**
  String get unreadableMetadata;

  /// No description provided for @emptySourcesTitle.
  ///
  /// In zh, this message translates to:
  /// **'从一个文件夹开始'**
  String get emptySourcesTitle;

  /// No description provided for @emptySources.
  ///
  /// In zh, this message translates to:
  /// **'从左侧导入文件夹，在这里管理音乐来源'**
  String get emptySources;

  /// No description provided for @emptyLibrary.
  ///
  /// In zh, this message translates to:
  /// **'把喜欢的音乐放在这里'**
  String get emptyLibrary;

  /// No description provided for @emptyLibraryHint.
  ///
  /// In zh, this message translates to:
  /// **'从左侧导入文件夹，歌曲会保留在原来的位置'**
  String get emptyLibraryHint;

  /// No description provided for @unknownArtist.
  ///
  /// In zh, this message translates to:
  /// **'未知艺人'**
  String get unknownArtist;

  /// No description provided for @previousPage.
  ///
  /// In zh, this message translates to:
  /// **'上一页'**
  String get previousPage;

  /// No description provided for @nextPage.
  ///
  /// In zh, this message translates to:
  /// **'下一页'**
  String get nextPage;

  /// No description provided for @overlappingSource.
  ///
  /// In zh, this message translates to:
  /// **'文件夹与已有音乐来源重叠'**
  String get overlappingSource;

  /// No description provided for @folderSelectionFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法选择文件夹，请重新导入'**
  String get folderSelectionFailed;

  /// No description provided for @folderUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'无法访问文件夹'**
  String get folderUnavailable;

  /// No description provided for @scanIncomplete.
  ///
  /// In zh, this message translates to:
  /// **'扫描未完成'**
  String get scanIncomplete;

  /// No description provided for @scanBusy.
  ///
  /// In zh, this message translates to:
  /// **'正在扫描其他文件夹'**
  String get scanBusy;

  /// No description provided for @sourceLimit.
  ///
  /// In zh, this message translates to:
  /// **'音乐来源已达到 128 个'**
  String get sourceLimit;

  /// No description provided for @libraryUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'暂时无法打开音乐库，请重试'**
  String get libraryUnavailable;

  /// No description provided for @scanRunning.
  ///
  /// In zh, this message translates to:
  /// **'正在扫描'**
  String get scanRunning;

  /// No description provided for @scanComplete.
  ///
  /// In zh, this message translates to:
  /// **'扫描完成'**
  String get scanComplete;

  /// No description provided for @scanStopped.
  ///
  /// In zh, this message translates to:
  /// **'已停止，可继续扫描'**
  String get scanStopped;

  /// No description provided for @sourceUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'无法访问这个文件夹，请检查位置或设备连接后重试'**
  String get sourceUnavailable;

  /// No description provided for @libraryInUse.
  ///
  /// In zh, this message translates to:
  /// **'另一个 Shizuku 窗口正在使用音乐库，关闭该窗口后重试'**
  String get libraryInUse;

  /// No description provided for @collapseNavigation.
  ///
  /// In zh, this message translates to:
  /// **'收起导航'**
  String get collapseNavigation;

  /// No description provided for @newerLibrarySchema.
  ///
  /// In zh, this message translates to:
  /// **'当前版本无法打开此音乐库'**
  String get newerLibrarySchema;

  /// No description provided for @scanInterrupted.
  ///
  /// In zh, this message translates to:
  /// **'上次扫描未完成，可继续扫描'**
  String get scanInterrupted;

  /// No description provided for @nowPlaying.
  ///
  /// In zh, this message translates to:
  /// **'正在播放'**
  String get nowPlaying;

  /// No description provided for @openNowPlaying.
  ///
  /// In zh, this message translates to:
  /// **'打开正在播放'**
  String get openNowPlaying;

  /// No description provided for @backToLibrary.
  ///
  /// In zh, this message translates to:
  /// **'返回'**
  String get backToLibrary;

  /// No description provided for @nothingPlaying.
  ///
  /// In zh, this message translates to:
  /// **'暂无播放'**
  String get nothingPlaying;

  /// No description provided for @play.
  ///
  /// In zh, this message translates to:
  /// **'播放'**
  String get play;

  /// No description provided for @pause.
  ///
  /// In zh, this message translates to:
  /// **'暂停'**
  String get pause;

  /// No description provided for @replay.
  ///
  /// In zh, this message translates to:
  /// **'重新播放'**
  String get replay;

  /// No description provided for @volume.
  ///
  /// In zh, this message translates to:
  /// **'音量'**
  String get volume;

  /// No description provided for @mute.
  ///
  /// In zh, this message translates to:
  /// **'静音'**
  String get mute;

  /// No description provided for @unmute.
  ///
  /// In zh, this message translates to:
  /// **'恢复音量'**
  String get unmute;

  /// No description provided for @done.
  ///
  /// In zh, this message translates to:
  /// **'完成'**
  String get done;

  /// No description provided for @playbackPosition.
  ///
  /// In zh, this message translates to:
  /// **'播放进度'**
  String get playbackPosition;

  /// No description provided for @loadingTrack.
  ///
  /// In zh, this message translates to:
  /// **'正在打开歌曲'**
  String get loadingTrack;

  /// No description provided for @stoppingPlayback.
  ///
  /// In zh, this message translates to:
  /// **'正在停止播放'**
  String get stoppingPlayback;

  /// No description provided for @bufferingTrack.
  ///
  /// In zh, this message translates to:
  /// **'正在缓冲'**
  String get bufferingTrack;

  /// No description provided for @audioFileUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'无法读取'**
  String get audioFileUnavailable;

  /// No description provided for @audioInvalid.
  ///
  /// In zh, this message translates to:
  /// **'无法读取'**
  String get audioInvalid;

  /// No description provided for @audioOutputFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法输出'**
  String get audioOutputFailed;

  /// No description provided for @audioBackendUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'无法启动'**
  String get audioBackendUnavailable;

  /// No description provided for @trackActions.
  ///
  /// In zh, this message translates to:
  /// **'歌曲操作'**
  String get trackActions;

  /// No description provided for @openInExplorer.
  ///
  /// In zh, this message translates to:
  /// **'在资源管理器中打开'**
  String get openInExplorer;

  /// No description provided for @explorerUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'无法在资源管理器中打开'**
  String get explorerUnavailable;

  /// No description provided for @copySongInfo.
  ///
  /// In zh, this message translates to:
  /// **'复制歌曲信息'**
  String get copySongInfo;

  /// No description provided for @copySongTitle.
  ///
  /// In zh, this message translates to:
  /// **'复制歌名'**
  String get copySongTitle;

  /// No description provided for @copyArtistName.
  ///
  /// In zh, this message translates to:
  /// **'复制歌手名'**
  String get copyArtistName;

  /// No description provided for @copyAlbumName.
  ///
  /// In zh, this message translates to:
  /// **'复制专辑名'**
  String get copyAlbumName;

  /// No description provided for @copyUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'无法复制'**
  String get copyUnavailable;

  /// No description provided for @playNext.
  ///
  /// In zh, this message translates to:
  /// **'下一首播放'**
  String get playNext;

  /// No description provided for @addToQueue.
  ///
  /// In zh, this message translates to:
  /// **'加入队列'**
  String get addToQueue;

  /// No description provided for @audioPlaybackFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法播放'**
  String get audioPlaybackFailed;

  /// No description provided for @playbackQueue.
  ///
  /// In zh, this message translates to:
  /// **'播放队列'**
  String get playbackQueue;

  /// No description provided for @openQueue.
  ///
  /// In zh, this message translates to:
  /// **'打开队列'**
  String get openQueue;

  /// No description provided for @closeQueue.
  ///
  /// In zh, this message translates to:
  /// **'关闭队列'**
  String get closeQueue;

  /// No description provided for @clearQueue.
  ///
  /// In zh, this message translates to:
  /// **'清空队列'**
  String get clearQueue;

  /// No description provided for @emptyQueue.
  ///
  /// In zh, this message translates to:
  /// **'队列为空'**
  String get emptyQueue;

  /// No description provided for @locatePlayingTrack.
  ///
  /// In zh, this message translates to:
  /// **'定位当前歌曲'**
  String get locatePlayingTrack;

  /// No description provided for @locatePlayingFolder.
  ///
  /// In zh, this message translates to:
  /// **'定位到歌曲所在文件夹'**
  String get locatePlayingFolder;

  /// No description provided for @previousTrack.
  ///
  /// In zh, this message translates to:
  /// **'上一首'**
  String get previousTrack;

  /// No description provided for @nextTrack.
  ///
  /// In zh, this message translates to:
  /// **'下一首'**
  String get nextTrack;

  /// No description provided for @shufflePlayback.
  ///
  /// In zh, this message translates to:
  /// **'随机播放'**
  String get shufflePlayback;

  /// No description provided for @repeatOff.
  ///
  /// In zh, this message translates to:
  /// **'顺序播放'**
  String get repeatOff;

  /// No description provided for @repeatAll.
  ///
  /// In zh, this message translates to:
  /// **'列表循环'**
  String get repeatAll;

  /// No description provided for @repeatOne.
  ///
  /// In zh, this message translates to:
  /// **'单曲循环'**
  String get repeatOne;

  /// No description provided for @removeFromQueue.
  ///
  /// In zh, this message translates to:
  /// **'移出队列'**
  String get removeFromQueue;

  /// No description provided for @moveUp.
  ///
  /// In zh, this message translates to:
  /// **'上移'**
  String get moveUp;

  /// No description provided for @moveDown.
  ///
  /// In zh, this message translates to:
  /// **'下移'**
  String get moveDown;

  /// No description provided for @reorderTrack.
  ///
  /// In zh, this message translates to:
  /// **'拖动排序'**
  String get reorderTrack;

  /// No description provided for @queueUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'无法读取队列'**
  String get queueUnavailable;

  /// No description provided for @queueLimitReached.
  ///
  /// In zh, this message translates to:
  /// **'队列已满'**
  String get queueLimitReached;

  /// No description provided for @loadingQueue.
  ///
  /// In zh, this message translates to:
  /// **'正在读取队列'**
  String get loadingQueue;

  /// No description provided for @viewQueue.
  ///
  /// In zh, this message translates to:
  /// **'查看队列'**
  String get viewQueue;

  /// No description provided for @skippedTracks.
  ///
  /// In zh, this message translates to:
  /// **'已跳过 {count} 首'**
  String skippedTracks(int count);

  /// No description provided for @queueTrackCount.
  ///
  /// In zh, this message translates to:
  /// **'{count} 首'**
  String queueTrackCount(int count);

  /// No description provided for @lyricsUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'暂无歌词'**
  String get lyricsUnavailable;

  /// No description provided for @lyricsReadUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'无法读取歌词'**
  String get lyricsReadUnavailable;

  /// No description provided for @lyricsReturnToCurrent.
  ///
  /// In zh, this message translates to:
  /// **'返回当前歌词'**
  String get lyricsReturnToCurrent;

  /// No description provided for @lyricsSeekTo.
  ///
  /// In zh, this message translates to:
  /// **'跳转至 {time}'**
  String lyricsSeekTo(String time);

  /// No description provided for @lyricsOffset.
  ///
  /// In zh, this message translates to:
  /// **'歌词偏移'**
  String get lyricsOffset;

  /// No description provided for @secondsUnit.
  ///
  /// In zh, this message translates to:
  /// **'秒'**
  String get secondsUnit;

  /// No description provided for @lyricsEarlier.
  ///
  /// In zh, this message translates to:
  /// **'提前 0.1 秒'**
  String get lyricsEarlier;

  /// No description provided for @lyricsLater.
  ///
  /// In zh, this message translates to:
  /// **'延后 0.1 秒'**
  String get lyricsLater;

  /// No description provided for @lyricsResetOffset.
  ///
  /// In zh, this message translates to:
  /// **'重置'**
  String get lyricsResetOffset;

  /// No description provided for @lyricsOffsetValue.
  ///
  /// In zh, this message translates to:
  /// **'偏移 {seconds} 秒'**
  String lyricsOffsetValue(String seconds);

  /// No description provided for @lyricsOffsetSaveFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法保存偏移'**
  String get lyricsOffsetSaveFailed;

  /// No description provided for @lyrics.
  ///
  /// In zh, this message translates to:
  /// **'歌词'**
  String get lyrics;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
