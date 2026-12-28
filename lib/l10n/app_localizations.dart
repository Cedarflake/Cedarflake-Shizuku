import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_ja.dart';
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
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('ja'),
    Locale('zh'),
  ];

  /// No description provided for @settingsCategories.
  ///
  /// In zh, this message translates to:
  /// **'设置分类'**
  String get settingsCategories;

  /// No description provided for @settingsAudioShort.
  ///
  /// In zh, this message translates to:
  /// **'音效'**
  String get settingsAudioShort;

  /// No description provided for @settingsAppearanceAndLyrics.
  ///
  /// In zh, this message translates to:
  /// **'外观与歌词'**
  String get settingsAppearanceAndLyrics;

  /// No description provided for @settingsSyncShort.
  ///
  /// In zh, this message translates to:
  /// **'同步'**
  String get settingsSyncShort;

  /// No description provided for @settingsWindowShort.
  ///
  /// In zh, this message translates to:
  /// **'窗口'**
  String get settingsWindowShort;

  /// No description provided for @settingsGapless.
  ///
  /// In zh, this message translates to:
  /// **'无缝播放'**
  String get settingsGapless;

  /// No description provided for @settingsEqualizerOff.
  ///
  /// In zh, this message translates to:
  /// **'未启用'**
  String get settingsEqualizerOff;

  /// No description provided for @settingsAccent.
  ///
  /// In zh, this message translates to:
  /// **'主题色'**
  String get settingsAccent;

  /// No description provided for @settingsAccentLilac.
  ///
  /// In zh, this message translates to:
  /// **'雾紫'**
  String get settingsAccentLilac;

  /// No description provided for @settingsAccentRose.
  ///
  /// In zh, this message translates to:
  /// **'晚樱'**
  String get settingsAccentRose;

  /// No description provided for @settingsAccentSea.
  ///
  /// In zh, this message translates to:
  /// **'松石'**
  String get settingsAccentSea;

  /// No description provided for @settingsAccentAmber.
  ///
  /// In zh, this message translates to:
  /// **'琥珀'**
  String get settingsAccentAmber;

  /// No description provided for @settingsReduceMotion.
  ///
  /// In zh, this message translates to:
  /// **'减少动态效果'**
  String get settingsReduceMotion;

  /// No description provided for @appName.
  ///
  /// In zh, this message translates to:
  /// **'Shizuku'**
  String get appName;

  /// No description provided for @updatesTitle.
  ///
  /// In zh, this message translates to:
  /// **'应用更新'**
  String get updatesTitle;

  /// No description provided for @updateInstalled.
  ///
  /// In zh, this message translates to:
  /// **'安装版'**
  String get updateInstalled;

  /// No description provided for @updatePortable.
  ///
  /// In zh, this message translates to:
  /// **'便携版'**
  String get updatePortable;

  /// No description provided for @updateSystem.
  ///
  /// In zh, this message translates to:
  /// **'由 Windows 管理更新'**
  String get updateSystem;

  /// No description provided for @updateCheck.
  ///
  /// In zh, this message translates to:
  /// **'检查更新'**
  String get updateCheck;

  /// No description provided for @updateAutomatic.
  ///
  /// In zh, this message translates to:
  /// **'自动检查更新'**
  String get updateAutomatic;

  /// No description provided for @updateAutomaticHelp.
  ///
  /// In zh, this message translates to:
  /// **'每天向 GitHub 检查一次。有新版时提醒我，下载前先询问。'**
  String get updateAutomaticHelp;

  /// No description provided for @updateChecking.
  ///
  /// In zh, this message translates to:
  /// **'正在检查更新…'**
  String get updateChecking;

  /// No description provided for @updateCurrent.
  ///
  /// In zh, this message translates to:
  /// **'已是最新版本'**
  String get updateCurrent;

  /// No description provided for @updateAvailable.
  ///
  /// In zh, this message translates to:
  /// **'发现新版本 {version}'**
  String updateAvailable(String version);

  /// No description provided for @updateDownloading.
  ///
  /// In zh, this message translates to:
  /// **'正在下载更新 {percent}%'**
  String updateDownloading(int percent);

  /// No description provided for @updateReady.
  ///
  /// In zh, this message translates to:
  /// **'{version} 已校验，重启后更新'**
  String updateReady(String version);

  /// No description provided for @updateRestarting.
  ///
  /// In zh, this message translates to:
  /// **'正在准备重启…'**
  String get updateRestarting;

  /// No description provided for @updateDownload.
  ///
  /// In zh, this message translates to:
  /// **'下载更新'**
  String get updateDownload;

  /// No description provided for @updateRestart.
  ///
  /// In zh, this message translates to:
  /// **'重启并更新'**
  String get updateRestart;

  /// No description provided for @updateCancel.
  ///
  /// In zh, this message translates to:
  /// **'取消'**
  String get updateCancel;

  /// No description provided for @updateFailed.
  ///
  /// In zh, this message translates to:
  /// **'上次更新未完成，请重新检查'**
  String get updateFailed;

  /// No description provided for @updateDone.
  ///
  /// In zh, this message translates to:
  /// **'已更新至 {version}'**
  String updateDone(String version);

  /// No description provided for @updateNetworkError.
  ///
  /// In zh, this message translates to:
  /// **'无法获取更新，请检查网络后重试'**
  String get updateNetworkError;

  /// No description provided for @updateInvalid.
  ///
  /// In zh, this message translates to:
  /// **'更新文件未通过校验，请重新检查更新'**
  String get updateInvalid;

  /// No description provided for @updatePreferencesError.
  ///
  /// In zh, this message translates to:
  /// **'未能保存更新偏好，请重试'**
  String get updatePreferencesError;

  /// No description provided for @updateBusy.
  ///
  /// In zh, this message translates to:
  /// **'请在曲库操作结束后重试'**
  String get updateBusy;

  /// No description provided for @updateHandoffError.
  ///
  /// In zh, this message translates to:
  /// **'无法启动更新，请重新检查更新'**
  String get updateHandoffError;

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

  /// No description provided for @settingsPlaybackAndEffects.
  ///
  /// In zh, this message translates to:
  /// **'播放与音效'**
  String get settingsPlaybackAndEffects;

  /// No description provided for @settingsOutputAndSync.
  ///
  /// In zh, this message translates to:
  /// **'输出与同步'**
  String get settingsOutputAndSync;

  /// No description provided for @settingsAppearance.
  ///
  /// In zh, this message translates to:
  /// **'外观'**
  String get settingsAppearance;

  /// No description provided for @settingsWindowAndShortcuts.
  ///
  /// In zh, this message translates to:
  /// **'窗口与快捷键'**
  String get settingsWindowAndShortcuts;

  /// No description provided for @settingsLanguage.
  ///
  /// In zh, this message translates to:
  /// **'界面语言'**
  String get settingsLanguage;

  /// No description provided for @settingsLanguageHelp.
  ///
  /// In zh, this message translates to:
  /// **'歌曲信息和歌词保留原文'**
  String get settingsLanguageHelp;

  /// No description provided for @languageSystem.
  ///
  /// In zh, this message translates to:
  /// **'跟随系统'**
  String get languageSystem;

  /// No description provided for @languageChinese.
  ///
  /// In zh, this message translates to:
  /// **'简体中文'**
  String get languageChinese;

  /// No description provided for @languageEnglish.
  ///
  /// In zh, this message translates to:
  /// **'English'**
  String get languageEnglish;

  /// No description provided for @languageJapanese.
  ///
  /// In zh, this message translates to:
  /// **'日本語'**
  String get languageJapanese;

  /// No description provided for @playbackRate.
  ///
  /// In zh, this message translates to:
  /// **'播放倍速'**
  String get playbackRate;

  /// No description provided for @resetPlaybackRate.
  ///
  /// In zh, this message translates to:
  /// **'恢复原速'**
  String get resetPlaybackRate;

  /// No description provided for @playbackPitch.
  ///
  /// In zh, this message translates to:
  /// **'倍速时的音调'**
  String get playbackPitch;

  /// No description provided for @preservePitch.
  ///
  /// In zh, this message translates to:
  /// **'保持原调'**
  String get preservePitch;

  /// No description provided for @preservePitchHelp.
  ///
  /// In zh, this message translates to:
  /// **'调整倍速时保持原有音高'**
  String get preservePitchHelp;

  /// No description provided for @followRate.
  ///
  /// In zh, this message translates to:
  /// **'随倍速变化'**
  String get followRate;

  /// No description provided for @followRateHelp.
  ///
  /// In zh, this message translates to:
  /// **'加速时音调升高，减速时降低'**
  String get followRateHelp;

  /// No description provided for @seekBack15.
  ///
  /// In zh, this message translates to:
  /// **'快退 15 秒'**
  String get seekBack15;

  /// No description provided for @seekForward15.
  ///
  /// In zh, this message translates to:
  /// **'快进 15 秒'**
  String get seekForward15;

  /// No description provided for @morePlayback.
  ///
  /// In zh, this message translates to:
  /// **'更多播放选项'**
  String get morePlayback;

  /// No description provided for @audioOutputDevice.
  ///
  /// In zh, this message translates to:
  /// **'输出设备'**
  String get audioOutputDevice;

  /// No description provided for @outputAutomatic.
  ///
  /// In zh, this message translates to:
  /// **'跟随系统'**
  String get outputAutomatic;

  /// No description provided for @outputDisconnected.
  ///
  /// In zh, this message translates to:
  /// **'已断开'**
  String get outputDisconnected;

  /// No description provided for @outputUnidentified.
  ///
  /// In zh, this message translates to:
  /// **'无法识别系统当前的输出设备，手动选择设备后可校准波浪'**
  String get outputUnidentified;

  /// No description provided for @outputFallback.
  ///
  /// In zh, this message translates to:
  /// **'暂时跟随系统 · {name}'**
  String outputFallback(String name);

  /// No description provided for @outputReconnect.
  ///
  /// In zh, this message translates to:
  /// **'断开时跟随系统，重连后自动切回'**
  String get outputReconnect;

  /// No description provided for @crossfadeTitle.
  ///
  /// In zh, this message translates to:
  /// **'交叉淡化'**
  String get crossfadeTitle;

  /// No description provided for @crossfadeHelp.
  ///
  /// In zh, this message translates to:
  /// **'上一首淡出时，下一首逐渐响起'**
  String get crossfadeHelp;

  /// No description provided for @crossfadeDuration.
  ///
  /// In zh, this message translates to:
  /// **'淡化时长'**
  String get crossfadeDuration;

  /// No description provided for @crossfadePending.
  ///
  /// In zh, this message translates to:
  /// **'暂停或切歌后生效'**
  String get crossfadePending;

  /// No description provided for @loudnessMode.
  ///
  /// In zh, this message translates to:
  /// **'响度均衡'**
  String get loudnessMode;

  /// No description provided for @loudnessHelp.
  ///
  /// In zh, this message translates to:
  /// **'根据 ReplayGain 标签调整音量'**
  String get loudnessHelp;

  /// No description provided for @loudnessOff.
  ///
  /// In zh, this message translates to:
  /// **'关闭'**
  String get loudnessOff;

  /// No description provided for @loudnessAuto.
  ///
  /// In zh, this message translates to:
  /// **'自动'**
  String get loudnessAuto;

  /// No description provided for @loudnessTrack.
  ///
  /// In zh, this message translates to:
  /// **'曲目均衡'**
  String get loudnessTrack;

  /// No description provided for @loudnessAlbum.
  ///
  /// In zh, this message translates to:
  /// **'专辑均衡'**
  String get loudnessAlbum;

  /// No description provided for @equalizerHelp.
  ///
  /// In zh, this message translates to:
  /// **'调整频段、前级增益和预设'**
  String get equalizerHelp;

  /// No description provided for @r8Equalizer.
  ///
  /// In zh, this message translates to:
  /// **'均衡器'**
  String get r8Equalizer;

  /// No description provided for @r8EqEnable.
  ///
  /// In zh, this message translates to:
  /// **'启用均衡器'**
  String get r8EqEnable;

  /// No description provided for @r8EqPreset.
  ///
  /// In zh, this message translates to:
  /// **'预设'**
  String get r8EqPreset;

  /// No description provided for @r8EqFlat.
  ///
  /// In zh, this message translates to:
  /// **'原声'**
  String get r8EqFlat;

  /// No description provided for @r8EqPop.
  ///
  /// In zh, this message translates to:
  /// **'流行'**
  String get r8EqPop;

  /// No description provided for @r8EqRock.
  ///
  /// In zh, this message translates to:
  /// **'摇滚'**
  String get r8EqRock;

  /// No description provided for @r8EqElectronic.
  ///
  /// In zh, this message translates to:
  /// **'电子'**
  String get r8EqElectronic;

  /// No description provided for @r8EqClassical.
  ///
  /// In zh, this message translates to:
  /// **'古典'**
  String get r8EqClassical;

  /// No description provided for @r8EqJazz.
  ///
  /// In zh, this message translates to:
  /// **'爵士'**
  String get r8EqJazz;

  /// No description provided for @r8EqVocal.
  ///
  /// In zh, this message translates to:
  /// **'人声增强'**
  String get r8EqVocal;

  /// No description provided for @r8EqBass.
  ///
  /// In zh, this message translates to:
  /// **'低音增强'**
  String get r8EqBass;

  /// No description provided for @r8EqTreble.
  ///
  /// In zh, this message translates to:
  /// **'高音增强'**
  String get r8EqTreble;

  /// No description provided for @r8EqCustom.
  ///
  /// In zh, this message translates to:
  /// **'自定义'**
  String get r8EqCustom;

  /// No description provided for @r8EqAdvanced.
  ///
  /// In zh, this message translates to:
  /// **'高级选项'**
  String get r8EqAdvanced;

  /// No description provided for @r8EqPreamp.
  ///
  /// In zh, this message translates to:
  /// **'前级增益'**
  String get r8EqPreamp;

  /// No description provided for @r8EqRange.
  ///
  /// In zh, this message translates to:
  /// **'扩展调节范围'**
  String get r8EqRange;

  /// No description provided for @r8EqRangeRequired.
  ///
  /// In zh, this message translates to:
  /// **'当前增益超过 ±6 dB，已扩展至 ±12 dB'**
  String get r8EqRangeRequired;

  /// No description provided for @r8EqAutoPreamp.
  ///
  /// In zh, this message translates to:
  /// **'自动前级补偿'**
  String get r8EqAutoPreamp;

  /// No description provided for @r8EqCompensation.
  ///
  /// In zh, this message translates to:
  /// **'当前补偿 {gain} dB'**
  String r8EqCompensation(String gain);

  /// No description provided for @r8EqProtect.
  ///
  /// In zh, this message translates to:
  /// **'自动防削波'**
  String get r8EqProtect;

  /// No description provided for @r8EqByDevice.
  ///
  /// In zh, this message translates to:
  /// **'按输出设备记忆均衡器'**
  String get r8EqByDevice;

  /// No description provided for @r8EqSaved.
  ///
  /// In zh, this message translates to:
  /// **'自定义预设'**
  String get r8EqSaved;

  /// No description provided for @r8EqSaveAs.
  ///
  /// In zh, this message translates to:
  /// **'另存为新预设'**
  String get r8EqSaveAs;

  /// No description provided for @r8EqPresetName.
  ///
  /// In zh, this message translates to:
  /// **'预设名称'**
  String get r8EqPresetName;

  /// No description provided for @r8EqPresetExists.
  ///
  /// In zh, this message translates to:
  /// **'此名称已被使用'**
  String get r8EqPresetExists;

  /// No description provided for @r8EqRename.
  ///
  /// In zh, this message translates to:
  /// **'重命名'**
  String get r8EqRename;

  /// No description provided for @r8EqOverwrite.
  ///
  /// In zh, this message translates to:
  /// **'用当前调节覆盖'**
  String get r8EqOverwrite;

  /// No description provided for @r8EqDelete.
  ///
  /// In zh, this message translates to:
  /// **'删除'**
  String get r8EqDelete;

  /// No description provided for @r8EqConfirmDelete.
  ///
  /// In zh, this message translates to:
  /// **'删除预设「{name}」？'**
  String r8EqConfirmDelete(String name);

  /// No description provided for @r8EqConfirmOverwrite.
  ///
  /// In zh, this message translates to:
  /// **'用当前调节覆盖「{name}」？'**
  String r8EqConfirmOverwrite(String name);

  /// No description provided for @r8EqActions.
  ///
  /// In zh, this message translates to:
  /// **'预设操作'**
  String get r8EqActions;

  /// No description provided for @r8EqReset.
  ///
  /// In zh, this message translates to:
  /// **'重置'**
  String get r8EqReset;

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

  /// No description provided for @waveSyncByDevice.
  ///
  /// In zh, this message translates to:
  /// **'按设备保存校准结果'**
  String get waveSyncByDevice;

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

  /// No description provided for @checkingFolder.
  ///
  /// In zh, this message translates to:
  /// **'正在核对文件夹 · 已检查 {count} 项'**
  String checkingFolder(int count);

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

  /// No description provided for @waitingForAudioOutput.
  ///
  /// In zh, this message translates to:
  /// **'正在等待音频输出设备'**
  String get waitingForAudioOutput;

  /// No description provided for @noAudioOutput.
  ///
  /// In zh, this message translates to:
  /// **'无法播放，请检查输出设备'**
  String get noAudioOutput;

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

  /// No description provided for @openInFinder.
  ///
  /// In zh, this message translates to:
  /// **'在访达中显示'**
  String get openInFinder;

  /// No description provided for @finderUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'无法在访达中显示'**
  String get finderUnavailable;

  /// No description provided for @openInFiles.
  ///
  /// In zh, this message translates to:
  /// **'在文件管理器中打开'**
  String get openInFiles;

  /// No description provided for @filesUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'无法在文件管理器中打开'**
  String get filesUnavailable;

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
  /// **'从 {time} 播放'**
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

  /// No description provided for @home.
  ///
  /// In zh, this message translates to:
  /// **'首页'**
  String get home;

  /// No description provided for @favorites.
  ///
  /// In zh, this message translates to:
  /// **'收藏'**
  String get favorites;

  /// No description provided for @playlists.
  ///
  /// In zh, this message translates to:
  /// **'歌单'**
  String get playlists;

  /// No description provided for @likedSongs.
  ///
  /// In zh, this message translates to:
  /// **'喜欢的歌曲'**
  String get likedSongs;

  /// No description provided for @recentPlayed.
  ///
  /// In zh, this message translates to:
  /// **'最近播放'**
  String get recentPlayed;

  /// No description provided for @recentAdded.
  ///
  /// In zh, this message translates to:
  /// **'最近添加'**
  String get recentAdded;

  /// No description provided for @listenedTo.
  ///
  /// In zh, this message translates to:
  /// **'听至 {time}'**
  String listenedTo(String time);

  /// No description provided for @continueListening.
  ///
  /// In zh, this message translates to:
  /// **'继续播放'**
  String get continueListening;

  /// No description provided for @viewAll.
  ///
  /// In zh, this message translates to:
  /// **'查看全部'**
  String get viewAll;

  /// No description provided for @noHistory.
  ///
  /// In zh, this message translates to:
  /// **'还没有播放记录'**
  String get noHistory;

  /// No description provided for @historyHint.
  ///
  /// In zh, this message translates to:
  /// **'从音乐库选择一首歌开始播放'**
  String get historyHint;

  /// No description provided for @listenCount.
  ///
  /// In zh, this message translates to:
  /// **'播放次数'**
  String get listenCount;

  /// No description provided for @selectSong.
  ///
  /// In zh, this message translates to:
  /// **'选择「{song}」'**
  String selectSong(String song);

  /// No description provided for @deselectSong.
  ///
  /// In zh, this message translates to:
  /// **'取消选择「{song}」'**
  String deselectSong(String song);

  /// No description provided for @songsSelected.
  ///
  /// In zh, this message translates to:
  /// **'已选 {count} 首'**
  String songsSelected(int count);

  /// No description provided for @closeSelection.
  ///
  /// In zh, this message translates to:
  /// **'取消选择'**
  String get closeSelection;

  /// No description provided for @selectAllSongs.
  ///
  /// In zh, this message translates to:
  /// **'全选'**
  String get selectAllSongs;

  /// No description provided for @likeSong.
  ///
  /// In zh, this message translates to:
  /// **'喜欢'**
  String get likeSong;

  /// No description provided for @unlikeSong.
  ///
  /// In zh, this message translates to:
  /// **'取消喜欢'**
  String get unlikeSong;

  /// No description provided for @saveAlbum.
  ///
  /// In zh, this message translates to:
  /// **'收藏专辑'**
  String get saveAlbum;

  /// No description provided for @unsaveAlbum.
  ///
  /// In zh, this message translates to:
  /// **'取消收藏专辑'**
  String get unsaveAlbum;

  /// No description provided for @addToPlaylist.
  ///
  /// In zh, this message translates to:
  /// **'添加到歌单'**
  String get addToPlaylist;

  /// No description provided for @choosePlaylist.
  ///
  /// In zh, this message translates to:
  /// **'选择歌单'**
  String get choosePlaylist;

  /// No description provided for @newPlaylist.
  ///
  /// In zh, this message translates to:
  /// **'新建歌单'**
  String get newPlaylist;

  /// No description provided for @editPlaylist.
  ///
  /// In zh, this message translates to:
  /// **'编辑歌单'**
  String get editPlaylist;

  /// No description provided for @deletePlaylist.
  ///
  /// In zh, this message translates to:
  /// **'删除歌单'**
  String get deletePlaylist;

  /// No description provided for @playlistName.
  ///
  /// In zh, this message translates to:
  /// **'歌单名称'**
  String get playlistName;

  /// No description provided for @playlistDescription.
  ///
  /// In zh, this message translates to:
  /// **'简介（选填）'**
  String get playlistDescription;

  /// No description provided for @playlistCreate.
  ///
  /// In zh, this message translates to:
  /// **'创建'**
  String get playlistCreate;

  /// No description provided for @saveChanges.
  ///
  /// In zh, this message translates to:
  /// **'保存'**
  String get saveChanges;

  /// No description provided for @playlistActions.
  ///
  /// In zh, this message translates to:
  /// **'歌单操作'**
  String get playlistActions;

  /// No description provided for @removeFromPlaylist.
  ///
  /// In zh, this message translates to:
  /// **'移出歌单'**
  String get removeFromPlaylist;

  /// No description provided for @sortByDrag.
  ///
  /// In zh, this message translates to:
  /// **'拖动排序'**
  String get sortByDrag;

  /// No description provided for @collectionHours.
  ///
  /// In zh, this message translates to:
  /// **'{hours} 小时'**
  String collectionHours(int hours);

  /// No description provided for @collectionHoursMinutes.
  ///
  /// In zh, this message translates to:
  /// **'{hours} 小时 {minutes} 分钟'**
  String collectionHoursMinutes(int hours, int minutes);

  /// No description provided for @collectionMinutes.
  ///
  /// In zh, this message translates to:
  /// **'{minutes} 分钟'**
  String collectionMinutes(int minutes);

  /// No description provided for @collectionMinutesSeconds.
  ///
  /// In zh, this message translates to:
  /// **'{minutes} 分 {seconds} 秒'**
  String collectionMinutesSeconds(int minutes, int seconds);

  /// No description provided for @collectionSeconds.
  ///
  /// In zh, this message translates to:
  /// **'{seconds} 秒'**
  String collectionSeconds(int seconds);

  /// No description provided for @deletePlaylistConfirm.
  ///
  /// In zh, this message translates to:
  /// **'删除「{name}」？仅由这张歌单收录的歌曲会移出音乐库，原文件保留。'**
  String deletePlaylistConfirm(String name);

  /// No description provided for @playlistAdded.
  ///
  /// In zh, this message translates to:
  /// **'已添加 {count} 首'**
  String playlistAdded(int count);

  /// No description provided for @playlistDuplicates.
  ///
  /// In zh, this message translates to:
  /// **'已添加 {count} 首，跳过 {duplicates} 首重复歌曲'**
  String playlistDuplicates(int count, int duplicates);

  /// No description provided for @alreadyInPlaylist.
  ///
  /// In zh, this message translates to:
  /// **'已在歌单中'**
  String get alreadyInPlaylist;

  /// No description provided for @playlistError.
  ///
  /// In zh, this message translates to:
  /// **'无法更新歌单，请重试'**
  String get playlistError;

  /// No description provided for @collectionError.
  ///
  /// In zh, this message translates to:
  /// **'无法更新收藏，请重试'**
  String get collectionError;

  /// No description provided for @listChanged.
  ///
  /// In zh, this message translates to:
  /// **'列表已更新，请重新选择'**
  String get listChanged;

  /// No description provided for @noFavoriteSongs.
  ///
  /// In zh, this message translates to:
  /// **'还没有喜欢的歌曲'**
  String get noFavoriteSongs;

  /// No description provided for @noFavoriteSongsHint.
  ///
  /// In zh, this message translates to:
  /// **'点击歌曲旁的爱心即可收藏'**
  String get noFavoriteSongsHint;

  /// No description provided for @noFavoriteAlbums.
  ///
  /// In zh, this message translates to:
  /// **'还没有收藏专辑'**
  String get noFavoriteAlbums;

  /// No description provided for @noFavoriteAlbumsHint.
  ///
  /// In zh, this message translates to:
  /// **'打开专辑，点击爱心即可收藏'**
  String get noFavoriteAlbumsHint;

  /// No description provided for @noPlaylists.
  ///
  /// In zh, this message translates to:
  /// **'还没有歌单'**
  String get noPlaylists;

  /// No description provided for @noPlaylistsHint.
  ///
  /// In zh, this message translates to:
  /// **'新建歌单或导入 M3U、M3U8 文件'**
  String get noPlaylistsHint;

  /// No description provided for @emptyPlaylist.
  ///
  /// In zh, this message translates to:
  /// **'歌单为空'**
  String get emptyPlaylist;

  /// No description provided for @emptyPlaylistHint.
  ///
  /// In zh, this message translates to:
  /// **'从歌曲菜单中选择「添加到歌单」'**
  String get emptyPlaylistHint;

  /// No description provided for @importPlaylist.
  ///
  /// In zh, this message translates to:
  /// **'导入歌单'**
  String get importPlaylist;

  /// No description provided for @exportPlaylist.
  ///
  /// In zh, this message translates to:
  /// **'导出歌单'**
  String get exportPlaylist;

  /// No description provided for @playlistExported.
  ///
  /// In zh, this message translates to:
  /// **'歌单已导出'**
  String get playlistExported;

  /// No description provided for @relativePaths.
  ///
  /// In zh, this message translates to:
  /// **'使用相对路径'**
  String get relativePaths;

  /// No description provided for @stoppingPlaylistImport.
  ///
  /// In zh, this message translates to:
  /// **'正在停止导入歌单'**
  String get stoppingPlaylistImport;

  /// No description provided for @libraryBusy.
  ///
  /// In zh, this message translates to:
  /// **'音乐库正在处理其他操作，请稍后重试'**
  String get libraryBusy;

  /// No description provided for @playlistImporting.
  ///
  /// In zh, this message translates to:
  /// **'正在导入歌单'**
  String get playlistImporting;

  /// No description provided for @playlistImportError.
  ///
  /// In zh, this message translates to:
  /// **'无法导入歌单，请检查文件'**
  String get playlistImportError;

  /// No description provided for @playlistExportError.
  ///
  /// In zh, this message translates to:
  /// **'无法导出歌单，请重新选择保存位置'**
  String get playlistExportError;

  /// No description provided for @playlistImported.
  ///
  /// In zh, this message translates to:
  /// **'已导入 {count} 首'**
  String playlistImported(int count);

  /// No description provided for @playlistUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'{count} 首暂不可用'**
  String playlistUnavailable(int count);

  /// No description provided for @playlistSkipped.
  ///
  /// In zh, this message translates to:
  /// **'跳过 {count} 项'**
  String playlistSkipped(int count);

  /// No description provided for @playlistRepeated.
  ///
  /// In zh, this message translates to:
  /// **'{count} 首重复'**
  String playlistRepeated(int count);

  /// No description provided for @playlistOrder.
  ///
  /// In zh, this message translates to:
  /// **'歌单顺序'**
  String get playlistOrder;

  /// No description provided for @coverPick.
  ///
  /// In zh, this message translates to:
  /// **'从专辑选择'**
  String get coverPick;

  /// No description provided for @coverChoose.
  ///
  /// In zh, this message translates to:
  /// **'选择封面'**
  String get coverChoose;

  /// No description provided for @coverReset.
  ///
  /// In zh, this message translates to:
  /// **'恢复自动封面'**
  String get coverReset;

  /// No description provided for @coverRemove.
  ///
  /// In zh, this message translates to:
  /// **'移除'**
  String get coverRemove;

  /// No description provided for @coverSaveAs.
  ///
  /// In zh, this message translates to:
  /// **'另存为'**
  String get coverSaveAs;

  /// No description provided for @coverFromPlaylist.
  ///
  /// In zh, this message translates to:
  /// **'本歌单'**
  String get coverFromPlaylist;

  /// No description provided for @allAlbums.
  ///
  /// In zh, this message translates to:
  /// **'全部专辑'**
  String get allAlbums;

  /// No description provided for @noArtwork.
  ///
  /// In zh, this message translates to:
  /// **'暂无可选封面'**
  String get noArtwork;

  /// No description provided for @coverLoadError.
  ///
  /// In zh, this message translates to:
  /// **'无法读取封面，请选择 PNG 或 JPEG 图片'**
  String get coverLoadError;

  /// No description provided for @coverSaveError.
  ///
  /// In zh, this message translates to:
  /// **'无法保存封面，请重新选择位置'**
  String get coverSaveError;

  /// No description provided for @coverSaved.
  ///
  /// In zh, this message translates to:
  /// **'封面已保存'**
  String get coverSaved;

  /// No description provided for @editTags.
  ///
  /// In zh, this message translates to:
  /// **'编辑歌曲信息'**
  String get editTags;

  /// No description provided for @editBatch.
  ///
  /// In zh, this message translates to:
  /// **'批量编辑'**
  String get editBatch;

  /// No description provided for @tagTitle.
  ///
  /// In zh, this message translates to:
  /// **'歌名'**
  String get tagTitle;

  /// No description provided for @tagArtist.
  ///
  /// In zh, this message translates to:
  /// **'艺人'**
  String get tagArtist;

  /// No description provided for @tagAlbum.
  ///
  /// In zh, this message translates to:
  /// **'专辑'**
  String get tagAlbum;

  /// No description provided for @tagBasics.
  ///
  /// In zh, this message translates to:
  /// **'基本信息'**
  String get tagBasics;

  /// No description provided for @tagFile.
  ///
  /// In zh, this message translates to:
  /// **'文件信息'**
  String get tagFile;

  /// No description provided for @tagLyrics.
  ///
  /// In zh, this message translates to:
  /// **'歌词'**
  String get tagLyrics;

  /// No description provided for @tagNumbering.
  ///
  /// In zh, this message translates to:
  /// **'自动编号'**
  String get tagNumbering;

  /// No description provided for @tagPreview.
  ///
  /// In zh, this message translates to:
  /// **'修改预览'**
  String get tagPreview;

  /// No description provided for @tagMixed.
  ///
  /// In zh, this message translates to:
  /// **'多个值'**
  String get tagMixed;

  /// No description provided for @tagKeep.
  ///
  /// In zh, this message translates to:
  /// **'保持原值'**
  String get tagKeep;

  /// No description provided for @tagUndo.
  ///
  /// In zh, this message translates to:
  /// **'撤销{field}的修改'**
  String tagUndo(String field);

  /// No description provided for @tagClear.
  ///
  /// In zh, this message translates to:
  /// **'清空{field}'**
  String tagClear(String field);

  /// No description provided for @tagCleared.
  ///
  /// In zh, this message translates to:
  /// **'清空'**
  String get tagCleared;

  /// No description provided for @tagImportLyrics.
  ///
  /// In zh, this message translates to:
  /// **'导入歌词'**
  String get tagImportLyrics;

  /// No description provided for @tagClearLyrics.
  ///
  /// In zh, this message translates to:
  /// **'清空歌词'**
  String get tagClearLyrics;

  /// No description provided for @tagEmbeddedLyrics.
  ///
  /// In zh, this message translates to:
  /// **'内嵌歌词'**
  String get tagEmbeddedLyrics;

  /// No description provided for @tagLyricsError.
  ///
  /// In zh, this message translates to:
  /// **'无法读取歌词，请选择 LRC 或 TXT 文件'**
  String get tagLyricsError;

  /// No description provided for @tagStart.
  ///
  /// In zh, this message translates to:
  /// **'起始编号'**
  String get tagStart;

  /// No description provided for @tagSaving.
  ///
  /// In zh, this message translates to:
  /// **'正在保存 {current} / {total}'**
  String tagSaving(int current, int total);

  /// No description provided for @tagSaved.
  ///
  /// In zh, this message translates to:
  /// **'已更新 {count} 首歌曲'**
  String tagSaved(int count);

  /// No description provided for @tagOpening.
  ///
  /// In zh, this message translates to:
  /// **'正在读取 {current} / {total}'**
  String tagOpening(int current, int total);

  /// No description provided for @tagUnsupported.
  ///
  /// In zh, this message translates to:
  /// **'此文件暂不支持编辑'**
  String get tagUnsupported;

  /// No description provided for @tagReadOnly.
  ///
  /// In zh, this message translates to:
  /// **'文件为只读'**
  String get tagReadOnly;

  /// No description provided for @tagChanged.
  ///
  /// In zh, this message translates to:
  /// **'文件已变化，请重新打开'**
  String get tagChanged;

  /// No description provided for @tagLocked.
  ///
  /// In zh, this message translates to:
  /// **'文件被占用，请稍后重试'**
  String get tagLocked;

  /// No description provided for @tagTooLarge.
  ///
  /// In zh, this message translates to:
  /// **'文件过大，暂不支持编辑'**
  String get tagTooLarge;

  /// No description provided for @tagInvalid.
  ///
  /// In zh, this message translates to:
  /// **'请检查标签内容'**
  String get tagInvalid;

  /// No description provided for @tagFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法保存，请重试'**
  String get tagFailed;

  /// No description provided for @tagLoadFailure.
  ///
  /// In zh, this message translates to:
  /// **'无法读取文件'**
  String get tagLoadFailure;

  /// No description provided for @tagPartial.
  ///
  /// In zh, this message translates to:
  /// **'有 {count} 首未保存'**
  String tagPartial(int count);

  /// No description provided for @tagYearHint.
  ///
  /// In zh, this message translates to:
  /// **'四位年份'**
  String get tagYearHint;

  /// No description provided for @tagNumberError.
  ///
  /// In zh, this message translates to:
  /// **'请输入 1 至 999999 的整数'**
  String get tagNumberError;

  /// No description provided for @tagEmpty.
  ///
  /// In zh, this message translates to:
  /// **'无'**
  String get tagEmpty;

  /// No description provided for @tagNewCover.
  ///
  /// In zh, this message translates to:
  /// **'新封面'**
  String get tagNewCover;

  /// No description provided for @tagArtwork.
  ///
  /// In zh, this message translates to:
  /// **'封面'**
  String get tagArtwork;

  /// No description provided for @tagNotEditable.
  ///
  /// In zh, this message translates to:
  /// **'{count} 首无法编辑'**
  String tagNotEditable(int count);

  /// No description provided for @tagRefreshFailed.
  ///
  /// In zh, this message translates to:
  /// **'文件已保存，曲库需要重新扫描'**
  String get tagRefreshFailed;

  /// No description provided for @tagStopAfterCurrent.
  ///
  /// In zh, this message translates to:
  /// **'保存当前歌曲后停止'**
  String get tagStopAfterCurrent;

  /// No description provided for @favoriteOrder.
  ///
  /// In zh, this message translates to:
  /// **'收藏顺序'**
  String get favoriteOrder;

  /// No description provided for @tagInOrder.
  ///
  /// In zh, this message translates to:
  /// **'按歌单顺序编号'**
  String get tagInOrder;

  /// No description provided for @tagInList.
  ///
  /// In zh, this message translates to:
  /// **'按列表顺序编号'**
  String get tagInList;

  /// No description provided for @tagUnchanged.
  ///
  /// In zh, this message translates to:
  /// **'未修改'**
  String get tagUnchanged;

  /// No description provided for @tagSame.
  ///
  /// In zh, this message translates to:
  /// **'不变'**
  String get tagSame;

  /// No description provided for @tagChangeCount.
  ///
  /// In zh, this message translates to:
  /// **'{count} 项'**
  String tagChangeCount(int count);

  /// No description provided for @tagPlanned.
  ///
  /// In zh, this message translates to:
  /// **'将修改 {count} 首 · {fields} 项'**
  String tagPlanned(int count, int fields);

  /// No description provided for @tagDone.
  ///
  /// In zh, this message translates to:
  /// **'已保存'**
  String get tagDone;

  /// No description provided for @tagOriginalCover.
  ///
  /// In zh, this message translates to:
  /// **'原封面'**
  String get tagOriginalCover;

  /// No description provided for @tagInvalidField.
  ///
  /// In zh, this message translates to:
  /// **'请检查{field}'**
  String tagInvalidField(String field);

  /// No description provided for @tagValueTooLong.
  ///
  /// In zh, this message translates to:
  /// **'{field}内容过长'**
  String tagValueTooLong(String field);

  /// No description provided for @tagSkippedOnly.
  ///
  /// In zh, this message translates to:
  /// **'没有可编辑的歌曲'**
  String get tagSkippedOnly;

  /// No description provided for @tagNumberLimit.
  ///
  /// In zh, this message translates to:
  /// **'最后一首的编号不能超过 999999'**
  String get tagNumberLimit;

  /// No description provided for @contentLoading.
  ///
  /// In zh, this message translates to:
  /// **'正在加载'**
  String get contentLoading;

  /// No description provided for @onWindowClose.
  ///
  /// In zh, this message translates to:
  /// **'关闭窗口时'**
  String get onWindowClose;

  /// No description provided for @closeHelp.
  ///
  /// In zh, this message translates to:
  /// **'点击关闭按钮或按 Alt + F4'**
  String get closeHelp;

  /// No description provided for @closeAlwaysAsk.
  ///
  /// In zh, this message translates to:
  /// **'每次询问'**
  String get closeAlwaysAsk;

  /// No description provided for @closeToTray.
  ///
  /// In zh, this message translates to:
  /// **'最小化到托盘'**
  String get closeToTray;

  /// No description provided for @exitApplication.
  ///
  /// In zh, this message translates to:
  /// **'退出应用'**
  String get exitApplication;

  /// No description provided for @closePromptTitle.
  ///
  /// In zh, this message translates to:
  /// **'关闭 Shizuku'**
  String get closePromptTitle;

  /// No description provided for @rememberClose.
  ///
  /// In zh, this message translates to:
  /// **'记住我的选择'**
  String get rememberClose;

  /// No description provided for @noSystemTray.
  ///
  /// In zh, this message translates to:
  /// **'托盘暂不可用'**
  String get noSystemTray;

  /// No description provided for @trayOpen.
  ///
  /// In zh, this message translates to:
  /// **'打开 Shizuku'**
  String get trayOpen;

  /// No description provided for @trayExit.
  ///
  /// In zh, this message translates to:
  /// **'退出'**
  String get trayExit;

  /// No description provided for @trayPaused.
  ///
  /// In zh, this message translates to:
  /// **'已暂停'**
  String get trayPaused;

  /// No description provided for @trayCompleted.
  ///
  /// In zh, this message translates to:
  /// **'播放结束'**
  String get trayCompleted;

  /// No description provided for @behaviorSaveError.
  ///
  /// In zh, this message translates to:
  /// **'无法保存设置'**
  String get behaviorSaveError;

  /// No description provided for @globalShortcuts.
  ///
  /// In zh, this message translates to:
  /// **'全局快捷键'**
  String get globalShortcuts;

  /// No description provided for @keyOccupied.
  ///
  /// In zh, this message translates to:
  /// **'快捷键不可用，请换一个组合'**
  String get keyOccupied;

  /// No description provided for @keyDuplicate.
  ///
  /// In zh, this message translates to:
  /// **'已用于其他操作'**
  String get keyDuplicate;

  /// No description provided for @keyInvalid.
  ///
  /// In zh, this message translates to:
  /// **'请使用 Ctrl 或 Alt 搭配字母、数字、方向键或功能键'**
  String get keyInvalid;

  /// No description provided for @keyUnset.
  ///
  /// In zh, this message translates to:
  /// **'未设置'**
  String get keyUnset;

  /// No description provided for @globalShortcutHelp.
  ///
  /// In zh, this message translates to:
  /// **'切换到其他应用后也能使用'**
  String get globalShortcutHelp;

  /// No description provided for @keyRecordHelp.
  ///
  /// In zh, this message translates to:
  /// **'退格键清除，Esc 取消'**
  String get keyRecordHelp;

  /// No description provided for @globalShortcutActions.
  ///
  /// In zh, this message translates to:
  /// **'快捷操作'**
  String get globalShortcutActions;

  /// No description provided for @togglePlayback.
  ///
  /// In zh, this message translates to:
  /// **'播放 / 暂停'**
  String get togglePlayback;

  /// No description provided for @volumeLouder.
  ///
  /// In zh, this message translates to:
  /// **'增大音量'**
  String get volumeLouder;

  /// No description provided for @volumeQuieter.
  ///
  /// In zh, this message translates to:
  /// **'减小音量'**
  String get volumeQuieter;

  /// No description provided for @toggleWindow.
  ///
  /// In zh, this message translates to:
  /// **'显示 / 隐藏窗口'**
  String get toggleWindow;

  /// No description provided for @recordShortcut.
  ///
  /// In zh, this message translates to:
  /// **'请按组合键'**
  String get recordShortcut;

  /// No description provided for @clearShortcuts.
  ///
  /// In zh, this message translates to:
  /// **'全部清除'**
  String get clearShortcuts;

  /// No description provided for @r7CoverColor.
  ///
  /// In zh, this message translates to:
  /// **'封面取色'**
  String get r7CoverColor;

  /// No description provided for @r7CoverColorHelp.
  ///
  /// In zh, this message translates to:
  /// **'用于播放页、迷你和全屏播放器'**
  String get r7CoverColorHelp;

  /// No description provided for @r7InterfaceFont.
  ///
  /// In zh, this message translates to:
  /// **'界面字体'**
  String get r7InterfaceFont;

  /// No description provided for @r7FontDefault.
  ///
  /// In zh, this message translates to:
  /// **'系统默认'**
  String get r7FontDefault;

  /// No description provided for @r7FontFollow.
  ///
  /// In zh, this message translates to:
  /// **'跟随界面'**
  String get r7FontFollow;

  /// No description provided for @r7FontYahei.
  ///
  /// In zh, this message translates to:
  /// **'微软雅黑'**
  String get r7FontYahei;

  /// No description provided for @r7FontDengxian.
  ///
  /// In zh, this message translates to:
  /// **'等线'**
  String get r7FontDengxian;

  /// No description provided for @r7FontSimsun.
  ///
  /// In zh, this message translates to:
  /// **'宋体'**
  String get r7FontSimsun;

  /// No description provided for @r7FontKaiti.
  ///
  /// In zh, this message translates to:
  /// **'楷体'**
  String get r7FontKaiti;

  /// No description provided for @r7LyricStyle.
  ///
  /// In zh, this message translates to:
  /// **'歌词样式'**
  String get r7LyricStyle;

  /// No description provided for @r7Font.
  ///
  /// In zh, this message translates to:
  /// **'字体'**
  String get r7Font;

  /// No description provided for @r7FontSize.
  ///
  /// In zh, this message translates to:
  /// **'字号'**
  String get r7FontSize;

  /// No description provided for @r7FontWeight.
  ///
  /// In zh, this message translates to:
  /// **'字重'**
  String get r7FontWeight;

  /// No description provided for @r7LineSpacing.
  ///
  /// In zh, this message translates to:
  /// **'行距'**
  String get r7LineSpacing;

  /// No description provided for @r7Alignment.
  ///
  /// In zh, this message translates to:
  /// **'对齐方式'**
  String get r7Alignment;

  /// No description provided for @r7AlignLeft.
  ///
  /// In zh, this message translates to:
  /// **'左对齐'**
  String get r7AlignLeft;

  /// No description provided for @r7AlignCenter.
  ///
  /// In zh, this message translates to:
  /// **'居中'**
  String get r7AlignCenter;

  /// No description provided for @r7AlignRight.
  ///
  /// In zh, this message translates to:
  /// **'右对齐'**
  String get r7AlignRight;

  /// No description provided for @r7PreviewBefore.
  ///
  /// In zh, this message translates to:
  /// **'我又翻到那一页'**
  String get r7PreviewBefore;

  /// No description provided for @r7PreviewActive.
  ///
  /// In zh, this message translates to:
  /// **'你在明信片背面画的那片海，直到今天还没有退潮'**
  String get r7PreviewActive;

  /// No description provided for @r7PreviewAfter.
  ///
  /// In zh, this message translates to:
  /// **'我试着沿虚线对折'**
  String get r7PreviewAfter;

  /// No description provided for @r7ResetLyricStyle.
  ///
  /// In zh, this message translates to:
  /// **'恢复默认'**
  String get r7ResetLyricStyle;

  /// No description provided for @r7AppearanceSaveFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法保存外观设置'**
  String get r7AppearanceSaveFailed;

  /// No description provided for @r7MiniPlayer.
  ///
  /// In zh, this message translates to:
  /// **'迷你播放器'**
  String get r7MiniPlayer;

  /// No description provided for @r7Fullscreen.
  ///
  /// In zh, this message translates to:
  /// **'全屏播放'**
  String get r7Fullscreen;

  /// No description provided for @r7ExitFullscreen.
  ///
  /// In zh, this message translates to:
  /// **'退出全屏'**
  String get r7ExitFullscreen;

  /// No description provided for @r7ShowVolume.
  ///
  /// In zh, this message translates to:
  /// **'调节音量'**
  String get r7ShowVolume;

  /// No description provided for @r7ShowTransport.
  ///
  /// In zh, this message translates to:
  /// **'返回播放控制'**
  String get r7ShowTransport;

  /// No description provided for @r7PinMini.
  ///
  /// In zh, this message translates to:
  /// **'窗口置顶'**
  String get r7PinMini;

  /// No description provided for @r7UnpinMini.
  ///
  /// In zh, this message translates to:
  /// **'取消置顶'**
  String get r7UnpinMini;

  /// No description provided for @previousAlbum.
  ///
  /// In zh, this message translates to:
  /// **'上一张专辑'**
  String get previousAlbum;

  /// No description provided for @nextAlbum.
  ///
  /// In zh, this message translates to:
  /// **'下一张专辑'**
  String get nextAlbum;

  /// No description provided for @showAlbumGrid.
  ///
  /// In zh, this message translates to:
  /// **'仅看封面网格'**
  String get showAlbumGrid;

  /// No description provided for @showAlbumShelf.
  ///
  /// In zh, this message translates to:
  /// **'显示黑胶唱片'**
  String get showAlbumShelf;

  /// No description provided for @albumTracks.
  ///
  /// In zh, this message translates to:
  /// **'专辑曲目'**
  String get albumTracks;

  /// No description provided for @savedAlbums.
  ///
  /// In zh, this message translates to:
  /// **'收藏专辑'**
  String get savedAlbums;

  /// No description provided for @favoriteActions.
  ///
  /// In zh, this message translates to:
  /// **'收藏操作'**
  String get favoriteActions;

  /// No description provided for @openAlbum.
  ///
  /// In zh, this message translates to:
  /// **'查看专辑'**
  String get openAlbum;

  /// No description provided for @openGenre.
  ///
  /// In zh, this message translates to:
  /// **'查看流派'**
  String get openGenre;

  /// No description provided for @chooseGenre.
  ///
  /// In zh, this message translates to:
  /// **'选择流派'**
  String get chooseGenre;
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
      <String>['en', 'ja', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'ja':
      return AppLocalizationsJa();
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
