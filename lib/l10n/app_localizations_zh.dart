// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get settingsCategories => '设置分类';

  @override
  String get settingsAudioShort => '音效';

  @override
  String get settingsAppearanceAndLyrics => '外观与歌词';

  @override
  String get settingsSyncShort => '同步';

  @override
  String get settingsWindowShort => '窗口';

  @override
  String get settingsGapless => '无缝播放';

  @override
  String get settingsEqualizerOff => '未启用';

  @override
  String get settingsAccent => '主题色';

  @override
  String get settingsAccentLilac => '雾紫';

  @override
  String get settingsAccentRose => '晚樱';

  @override
  String get settingsAccentSea => '松石';

  @override
  String get settingsAccentAmber => '琥珀';

  @override
  String get settingsReduceMotion => '减少动态效果';

  @override
  String get appName => 'Shizuku';

  @override
  String get updatesTitle => '应用更新';

  @override
  String get updateInstalled => '安装版';

  @override
  String get updatePortable => '便携版';

  @override
  String get updateSystem => '由 Windows 管理更新';

  @override
  String get updateCheck => '检查更新';

  @override
  String get updateAutomatic => '自动检查更新';

  @override
  String get updateAutomaticHelp => '每天向 GitHub 检查一次。有新版时提醒我，下载前先询问。';

  @override
  String get updateChecking => '正在检查更新…';

  @override
  String get updateCurrent => '已是最新版本';

  @override
  String updateAvailable(String version) {
    return '发现新版本 $version';
  }

  @override
  String updateDownloading(int percent) {
    return '正在下载更新 $percent%';
  }

  @override
  String updateReady(String version) {
    return '$version 已校验，重启后更新';
  }

  @override
  String get updateRestarting => '正在准备重启…';

  @override
  String get updateDownload => '下载更新';

  @override
  String get updateRestart => '重启并更新';

  @override
  String get updateCancel => '取消';

  @override
  String get updateFailed => '上次更新未完成，请重新检查';

  @override
  String updateDone(String version) {
    return '已更新至 $version';
  }

  @override
  String get updateNetworkError => '无法获取更新，请检查网络后重试';

  @override
  String get updateInvalid => '更新文件未通过校验，请重新检查更新';

  @override
  String get updatePreferencesError => '未能保存更新偏好，请重试';

  @override
  String get updateBusy => '请在曲库操作结束后重试';

  @override
  String get updateHandoffError => '无法启动更新，请重新检查更新';

  @override
  String get appDescription => '本地音乐播放器';

  @override
  String get settingsAbout => '关于';

  @override
  String get settingsVersion => '版本';

  @override
  String get openSourceLicenses => '开源许可';

  @override
  String get openSourceLicensesHelp => '查看 Shizuku 使用的开源软件与许可';

  @override
  String get settingsPlaybackAndEffects => '播放与音效';

  @override
  String get settingsOutputAndSync => '输出与同步';

  @override
  String get settingsAppearance => '外观';

  @override
  String get settingsWindowAndShortcuts => '窗口与快捷键';

  @override
  String get settingsLanguage => '界面语言';

  @override
  String get settingsLanguageHelp => '歌曲信息和歌词保留原文';

  @override
  String get languageSystem => '跟随系统';

  @override
  String get languageChinese => '简体中文';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageJapanese => '日本語';

  @override
  String get playbackRate => '播放倍速';

  @override
  String get resetPlaybackRate => '恢复原速';

  @override
  String get playbackPitch => '倍速时的音调';

  @override
  String get preservePitch => '保持原调';

  @override
  String get preservePitchHelp => '调整倍速时保持原有音高';

  @override
  String get followRate => '随倍速变化';

  @override
  String get followRateHelp => '加速时音调升高，减速时降低';

  @override
  String get seekBack15 => '快退 15 秒';

  @override
  String get seekForward15 => '快进 15 秒';

  @override
  String get morePlayback => '更多播放选项';

  @override
  String get audioOutputDevice => '输出设备';

  @override
  String get outputAutomatic => '跟随系统';

  @override
  String get outputDisconnected => '已断开';

  @override
  String get outputUnidentified => '无法识别系统当前的输出设备，手动选择设备后可校准波浪';

  @override
  String outputFallback(String name) {
    return '暂时跟随系统 · $name';
  }

  @override
  String get outputReconnect => '断开时跟随系统，重连后自动切回';

  @override
  String get crossfadeTitle => '交叉淡化';

  @override
  String get crossfadeHelp => '上一首淡出时，下一首逐渐响起';

  @override
  String get crossfadeDuration => '淡化时长';

  @override
  String get crossfadePending => '暂停或切歌后生效';

  @override
  String get loudnessMode => '响度均衡';

  @override
  String get loudnessHelp => '根据 ReplayGain 标签调整音量';

  @override
  String get loudnessOff => '关闭';

  @override
  String get loudnessAuto => '自动';

  @override
  String get loudnessTrack => '曲目均衡';

  @override
  String get loudnessAlbum => '专辑均衡';

  @override
  String get equalizerHelp => '调整频段、前级增益和预设';

  @override
  String get r8Equalizer => '均衡器';

  @override
  String get r8EqEnable => '启用均衡器';

  @override
  String get r8EqPreset => '预设';

  @override
  String get r8EqFlat => '原声';

  @override
  String get r8EqPop => '流行';

  @override
  String get r8EqRock => '摇滚';

  @override
  String get r8EqElectronic => '电子';

  @override
  String get r8EqClassical => '古典';

  @override
  String get r8EqJazz => '爵士';

  @override
  String get r8EqVocal => '人声增强';

  @override
  String get r8EqBass => '低音增强';

  @override
  String get r8EqTreble => '高音增强';

  @override
  String get r8EqCustom => '自定义';

  @override
  String get r8EqAdvanced => '高级选项';

  @override
  String get r8EqPreamp => '前级增益';

  @override
  String get r8EqRange => '扩展调节范围';

  @override
  String get r8EqRangeRequired => '当前增益超过 ±6 dB，已扩展至 ±12 dB';

  @override
  String get r8EqAutoPreamp => '自动前级补偿';

  @override
  String r8EqCompensation(String gain) {
    return '当前补偿 $gain dB';
  }

  @override
  String get r8EqProtect => '自动防削波';

  @override
  String get r8EqByDevice => '按输出设备记忆均衡器';

  @override
  String get r8EqSaved => '自定义预设';

  @override
  String get r8EqSaveAs => '另存为新预设';

  @override
  String get r8EqPresetName => '预设名称';

  @override
  String get r8EqPresetExists => '此名称已被使用';

  @override
  String get r8EqRename => '重命名';

  @override
  String get r8EqOverwrite => '用当前调节覆盖';

  @override
  String get r8EqDelete => '删除';

  @override
  String r8EqConfirmDelete(String name) {
    return '删除预设「$name」？';
  }

  @override
  String r8EqConfirmOverwrite(String name) {
    return '用当前调节覆盖「$name」？';
  }

  @override
  String get r8EqActions => '预设操作';

  @override
  String get r8EqReset => '重置';

  @override
  String get minimizeWindow => '最小化';

  @override
  String get maximizeWindow => '最大化';

  @override
  String get restoreWindow => '还原窗口';

  @override
  String get closeWindow => '关闭';

  @override
  String get closeFailed => '暂时无法关闭窗口，请重试';

  @override
  String get retry => '重试';

  @override
  String get navigation => '展开导航';

  @override
  String get importFolder => '导入文件夹';

  @override
  String get library => '音乐库';

  @override
  String get settings => '设置';

  @override
  String get theme => '应用主题';

  @override
  String get themeSystem => '跟随系统';

  @override
  String get themeLight => '浅色';

  @override
  String get themeDark => '深色';

  @override
  String get themeSaveFailed => '无法保存主题';

  @override
  String get waveSync => '波浪同步';

  @override
  String get waveSyncByDevice => '按设备保存校准结果';

  @override
  String get waveBluetoothHint => '蓝牙耳机可能有延迟，校准后波浪与音乐更同步';

  @override
  String get waveCalibrate => '去校准';

  @override
  String get waveNoOutput => '暂无输出设备';

  @override
  String get waveNoDelay => '无延迟补偿';

  @override
  String waveDelay(int ms) {
    return '延后 $ms ms';
  }

  @override
  String get waveDelayLabel => '波浪延后';

  @override
  String waveMilliseconds(int ms) {
    return '$ms ms';
  }

  @override
  String get waveEarlier => '提前 5 毫秒';

  @override
  String get waveLater => '延后 5 毫秒';

  @override
  String get wavePreview => '试听节拍';

  @override
  String get wavePausePreview => '暂停试听';

  @override
  String get waveFollow => '跟拍校准';

  @override
  String get waveTap => '跟拍';

  @override
  String get waveTapHint => '听到鼓点时点击，或按空格键';

  @override
  String waveProgress(int count, int total) {
    return '$count / $total';
  }

  @override
  String get waveRestart => '重新开始';

  @override
  String get waveBack => '返回微调';

  @override
  String get waveReset => '重置';

  @override
  String get waveCancel => '取消';

  @override
  String get waveSave => '保存';

  @override
  String get waveSaveError => '无法保存，请重试';

  @override
  String get waveMuted => '播放器已静音';

  @override
  String get waveUnavailable => '无法试听，请重试';

  @override
  String get waveInconsistent => '节拍不稳定，请再跟拍一次';

  @override
  String get musicSources => '音乐来源';

  @override
  String get songs => '歌曲';

  @override
  String get folders => '文件夹';

  @override
  String get shortSearch => '搜索';

  @override
  String albumCount(int count) {
    return '$count 张';
  }

  @override
  String artistCount(int count) {
    return '$count 位';
  }

  @override
  String genreCount(int count) {
    return '$count 种';
  }

  @override
  String folderCount(int count) {
    return '$count 个文件夹';
  }

  @override
  String get albums => '专辑';

  @override
  String get artists => '艺人';

  @override
  String get genres => '流派';

  @override
  String get unknownGenre => '未知流派';

  @override
  String get unknownAlbum => '未知专辑';

  @override
  String searchFor(String category) {
    return '搜索$category';
  }

  @override
  String get filterSearch => '筛选搜索结果';

  @override
  String get searchLibrary => '全库';

  @override
  String get searchHere => '当前范围';

  @override
  String scopedResults(String category, String scope) {
    return '$category · $scope';
  }

  @override
  String get searchResults => '搜索结果';

  @override
  String get clearSearch => '清除搜索';

  @override
  String get emptySearch => '没有匹配的结果';

  @override
  String get trySearch => '换个关键词试试';

  @override
  String get playAll => '全部播放';

  @override
  String get goBack => '返回';

  @override
  String get moreFolders => '上级文件夹';

  @override
  String get subfolders => '子文件夹';

  @override
  String get librarySort => '排序';

  @override
  String get orderTitle => '歌曲名';

  @override
  String get orderArtist => '艺人';

  @override
  String get orderAlbum => '专辑';

  @override
  String get orderDuration => '时长';

  @override
  String get orderSequence => '碟号与曲序';

  @override
  String get ascending => '升序';

  @override
  String get descending => '降序';

  @override
  String get sortFailed => '无法保存排序';

  @override
  String get songMissing => '文件不在原位置';

  @override
  String get locateSource => '重新定位';

  @override
  String get sourceMismatch => '所选文件夹与原音乐来源不匹配';

  @override
  String get cleanMissing => '清理失联歌曲';

  @override
  String get cleanUnplayable => '清理无法播放的歌曲';

  @override
  String get seeScanIssues => '查看扫描问题';

  @override
  String confirmClean(String folder, int count) {
    return '从音乐库移除「$folder」中 $count 首失联歌曲？\n磁盘上的文件会保留。';
  }

  @override
  String confirmCleanUnplayable(String folder, int count) {
    return '清理「$folder」中 $count 个无法播放文件的记录？\n原文件会保留，文件变化后会重新检查。';
  }

  @override
  String get cleanupChanged => '文件状态已变化，请重新查看';

  @override
  String get libraryCancel => '取消';

  @override
  String get libraryClean => '清理';

  @override
  String get emptyFolder => '这里还没有歌曲';

  @override
  String get emptyFolderHint => '添加歌曲后会自动更新';

  @override
  String get libraryOrderName => '名称';

  @override
  String get folderRoot => '音乐来源';

  @override
  String groupCount(int count) {
    return '$count 首';
  }

  @override
  String trackCount(int count) {
    return '$count 首歌曲';
  }

  @override
  String get stoppingScan => '正在停止扫描';

  @override
  String scanningFiles(int count) {
    return '正在扫描 · $count 项';
  }

  @override
  String checkingFolder(int count) {
    return '正在核对文件夹 · 已检查 $count 项';
  }

  @override
  String reviewingIssues(int count) {
    return '正在复查，还剩 $count 项';
  }

  @override
  String get reviewDone => '扫描问题已复查';

  @override
  String reviewRecovered(int count) {
    return '已补入 $count 首歌曲';
  }

  @override
  String get previewOnly => '仅试听时发声';

  @override
  String get chooseAgain => '重新选择';

  @override
  String get stopScan => '停止';

  @override
  String get scanAgain => '重新扫描';

  @override
  String get sourceActions => '文件夹操作';

  @override
  String get removeSource => '移除';

  @override
  String get resumeScan => '继续扫描';

  @override
  String get scanIssues => '扫描问题';

  @override
  String get retryAllIssues => '全部重试';

  @override
  String get retryingIssues => '正在重试';

  @override
  String get retryStopped => '已停止重试';

  @override
  String get issueUnresolved => '问题仍然存在';

  @override
  String get issueResolved => '已解决';

  @override
  String get noScanIssues => '本次扫描的问题已全部解决';

  @override
  String get issuesRetried => '已重试';

  @override
  String get retryIssuesUnavailable => '暂时无法重试';

  @override
  String get songInformation => '歌曲信息';

  @override
  String get songGenre => '流派';

  @override
  String get releaseYear => '发行年份';

  @override
  String get discNumber => '碟号';

  @override
  String get trackNumber => '曲序';

  @override
  String get albumArtist => '专辑艺人';

  @override
  String get fileName => '文件名';

  @override
  String get filePath => '路径';

  @override
  String get fileFormat => '格式';

  @override
  String get audioCodec => '编码';

  @override
  String get sampleRate => '采样率';

  @override
  String get audioBitrate => '比特率';

  @override
  String get averageBitrate => '平均比特率';

  @override
  String get bitDepth => '位深';

  @override
  String get audioChannels => '声道数';

  @override
  String get fileSize => '文件大小';

  @override
  String get songFileUnavailable => '无法读取文件，仅显示已有信息';

  @override
  String get scanCompleteWithIssues => '扫描完成，部分文件需检查';

  @override
  String get viewScanIssues => '查看';

  @override
  String get scanIssuesUnavailable => '暂时无法查看扫描问题';

  @override
  String scanIssueCount(int count) {
    return '$count 项';
  }

  @override
  String get skippedFile => '已跳过链接或尚未下载的文件';

  @override
  String get unreadableEntry => '无法读取文件或文件夹';

  @override
  String get unreadableMetadata => '无法完整读取歌曲信息';

  @override
  String get emptySourcesTitle => '从一个文件夹开始';

  @override
  String get emptySources => '从左侧导入文件夹，在这里管理音乐来源';

  @override
  String get emptyLibrary => '把喜欢的音乐放在这里';

  @override
  String get emptyLibraryHint => '从左侧导入文件夹，歌曲会保留在原来的位置';

  @override
  String get unknownArtist => '未知艺人';

  @override
  String get previousPage => '上一页';

  @override
  String get nextPage => '下一页';

  @override
  String get overlappingSource => '文件夹与已有音乐来源重叠';

  @override
  String get folderSelectionFailed => '无法选择文件夹，请重新导入';

  @override
  String get folderUnavailable => '无法访问文件夹';

  @override
  String get scanIncomplete => '扫描未完成';

  @override
  String get scanBusy => '正在扫描其他文件夹';

  @override
  String get sourceLimit => '音乐来源已达到 128 个';

  @override
  String get libraryUnavailable => '暂时无法打开音乐库，请重试';

  @override
  String get scanRunning => '正在扫描';

  @override
  String get scanComplete => '扫描完成';

  @override
  String get scanStopped => '已停止，可继续扫描';

  @override
  String get sourceUnavailable => '无法访问这个文件夹，请检查位置或设备连接后重试';

  @override
  String get libraryInUse => '另一个 Shizuku 窗口正在使用音乐库，关闭该窗口后重试';

  @override
  String get collapseNavigation => '收起导航';

  @override
  String get newerLibrarySchema => '当前版本无法打开此音乐库';

  @override
  String get scanInterrupted => '上次扫描未完成，可继续扫描';

  @override
  String get nowPlaying => '正在播放';

  @override
  String get openNowPlaying => '打开正在播放';

  @override
  String get backToLibrary => '返回';

  @override
  String get nothingPlaying => '暂无播放';

  @override
  String get play => '播放';

  @override
  String get pause => '暂停';

  @override
  String get replay => '重新播放';

  @override
  String get volume => '音量';

  @override
  String get mute => '静音';

  @override
  String get unmute => '恢复音量';

  @override
  String get done => '完成';

  @override
  String get playbackPosition => '播放进度';

  @override
  String get loadingTrack => '正在打开歌曲';

  @override
  String get stoppingPlayback => '正在停止播放';

  @override
  String get bufferingTrack => '正在缓冲';

  @override
  String get audioFileUnavailable => '无法读取';

  @override
  String get audioInvalid => '无法读取';

  @override
  String get waitingForAudioOutput => '正在等待音频输出设备';

  @override
  String get noAudioOutput => '无法播放，请检查输出设备';

  @override
  String get audioOutputFailed => '无法输出';

  @override
  String get audioBackendUnavailable => '无法启动';

  @override
  String get trackActions => '歌曲操作';

  @override
  String get openInFinder => '在访达中显示';

  @override
  String get finderUnavailable => '无法在访达中显示';

  @override
  String get openInFiles => '在文件管理器中打开';

  @override
  String get filesUnavailable => '无法在文件管理器中打开';

  @override
  String get openInExplorer => '在资源管理器中打开';

  @override
  String get explorerUnavailable => '无法在资源管理器中打开';

  @override
  String get copySongInfo => '复制歌曲信息';

  @override
  String get copySongTitle => '复制歌名';

  @override
  String get copyArtistName => '复制歌手名';

  @override
  String get copyAlbumName => '复制专辑名';

  @override
  String get copyUnavailable => '无法复制';

  @override
  String get playNext => '下一首播放';

  @override
  String get addToQueue => '加入队列';

  @override
  String get audioPlaybackFailed => '无法播放';

  @override
  String get playbackQueue => '播放队列';

  @override
  String get openQueue => '打开队列';

  @override
  String get closeQueue => '关闭队列';

  @override
  String get clearQueue => '清空队列';

  @override
  String get emptyQueue => '队列为空';

  @override
  String get locatePlayingTrack => '定位当前歌曲';

  @override
  String get locatePlayingFolder => '定位到歌曲所在文件夹';

  @override
  String get previousTrack => '上一首';

  @override
  String get nextTrack => '下一首';

  @override
  String get shufflePlayback => '随机播放';

  @override
  String get repeatOff => '顺序播放';

  @override
  String get repeatAll => '列表循环';

  @override
  String get repeatOne => '单曲循环';

  @override
  String get removeFromQueue => '移出队列';

  @override
  String get moveUp => '上移';

  @override
  String get moveDown => '下移';

  @override
  String get reorderTrack => '拖动排序';

  @override
  String get queueUnavailable => '无法读取队列';

  @override
  String get queueLimitReached => '队列已满';

  @override
  String get loadingQueue => '正在读取队列';

  @override
  String get viewQueue => '查看队列';

  @override
  String skippedTracks(int count) {
    return '已跳过 $count 首';
  }

  @override
  String queueTrackCount(int count) {
    return '$count 首';
  }

  @override
  String get lyricsUnavailable => '暂无歌词';

  @override
  String get lyricsReadUnavailable => '无法读取歌词';

  @override
  String get lyricsReturnToCurrent => '返回当前歌词';

  @override
  String lyricsSeekTo(String time) {
    return '从 $time 播放';
  }

  @override
  String get lyricsOffset => '歌词偏移';

  @override
  String get secondsUnit => '秒';

  @override
  String get lyricsEarlier => '提前 0.1 秒';

  @override
  String get lyricsLater => '延后 0.1 秒';

  @override
  String get lyricsResetOffset => '重置';

  @override
  String lyricsOffsetValue(String seconds) {
    return '偏移 $seconds 秒';
  }

  @override
  String get lyricsOffsetSaveFailed => '无法保存偏移';

  @override
  String get lyrics => '歌词';

  @override
  String get home => '首页';

  @override
  String get favorites => '收藏';

  @override
  String get playlists => '歌单';

  @override
  String get likedSongs => '喜欢的歌曲';

  @override
  String get recentPlayed => '最近播放';

  @override
  String get recentAdded => '最近添加';

  @override
  String listenedTo(String time) {
    return '听至 $time';
  }

  @override
  String get continueListening => '继续播放';

  @override
  String get viewAll => '查看全部';

  @override
  String get noHistory => '还没有播放记录';

  @override
  String get historyHint => '从音乐库选择一首歌开始播放';

  @override
  String get listenCount => '播放次数';

  @override
  String selectSong(String song) {
    return '选择「$song」';
  }

  @override
  String deselectSong(String song) {
    return '取消选择「$song」';
  }

  @override
  String songsSelected(int count) {
    return '已选 $count 首';
  }

  @override
  String get closeSelection => '取消选择';

  @override
  String get selectAllSongs => '全选';

  @override
  String get likeSong => '喜欢';

  @override
  String get unlikeSong => '取消喜欢';

  @override
  String get saveAlbum => '收藏专辑';

  @override
  String get unsaveAlbum => '取消收藏专辑';

  @override
  String get addToPlaylist => '添加到歌单';

  @override
  String get choosePlaylist => '选择歌单';

  @override
  String get newPlaylist => '新建歌单';

  @override
  String get editPlaylist => '编辑歌单';

  @override
  String get deletePlaylist => '删除歌单';

  @override
  String get playlistName => '歌单名称';

  @override
  String get playlistDescription => '简介（选填）';

  @override
  String get playlistCreate => '创建';

  @override
  String get saveChanges => '保存';

  @override
  String get playlistActions => '歌单操作';

  @override
  String get removeFromPlaylist => '移出歌单';

  @override
  String get sortByDrag => '拖动排序';

  @override
  String collectionHours(int hours) {
    return '$hours 小时';
  }

  @override
  String collectionHoursMinutes(int hours, int minutes) {
    return '$hours 小时 $minutes 分钟';
  }

  @override
  String collectionMinutes(int minutes) {
    return '$minutes 分钟';
  }

  @override
  String collectionMinutesSeconds(int minutes, int seconds) {
    return '$minutes 分 $seconds 秒';
  }

  @override
  String collectionSeconds(int seconds) {
    return '$seconds 秒';
  }

  @override
  String deletePlaylistConfirm(String name) {
    return '删除「$name」？仅由这张歌单收录的歌曲会移出音乐库，原文件保留。';
  }

  @override
  String playlistAdded(int count) {
    return '已添加 $count 首';
  }

  @override
  String playlistDuplicates(int count, int duplicates) {
    return '已添加 $count 首，跳过 $duplicates 首重复歌曲';
  }

  @override
  String get alreadyInPlaylist => '已在歌单中';

  @override
  String get playlistError => '无法更新歌单，请重试';

  @override
  String get collectionError => '无法更新收藏，请重试';

  @override
  String get listChanged => '列表已更新，请重新选择';

  @override
  String get noFavoriteSongs => '还没有喜欢的歌曲';

  @override
  String get noFavoriteSongsHint => '点击歌曲旁的爱心即可收藏';

  @override
  String get noFavoriteAlbums => '还没有收藏专辑';

  @override
  String get noFavoriteAlbumsHint => '打开专辑，点击爱心即可收藏';

  @override
  String get noPlaylists => '还没有歌单';

  @override
  String get noPlaylistsHint => '新建歌单或导入 M3U、M3U8 文件';

  @override
  String get emptyPlaylist => '歌单为空';

  @override
  String get emptyPlaylistHint => '从歌曲菜单中选择「添加到歌单」';

  @override
  String get importPlaylist => '导入歌单';

  @override
  String get exportPlaylist => '导出歌单';

  @override
  String get playlistExported => '歌单已导出';

  @override
  String get relativePaths => '使用相对路径';

  @override
  String get stoppingPlaylistImport => '正在停止导入歌单';

  @override
  String get libraryBusy => '音乐库正在处理其他操作，请稍后重试';

  @override
  String get playlistImporting => '正在导入歌单';

  @override
  String get playlistImportError => '无法导入歌单，请检查文件';

  @override
  String get playlistExportError => '无法导出歌单，请重新选择保存位置';

  @override
  String playlistImported(int count) {
    return '已导入 $count 首';
  }

  @override
  String playlistUnavailable(int count) {
    return '$count 首暂不可用';
  }

  @override
  String playlistSkipped(int count) {
    return '跳过 $count 项';
  }

  @override
  String playlistRepeated(int count) {
    return '$count 首重复';
  }

  @override
  String get playlistOrder => '歌单顺序';

  @override
  String get coverPick => '从专辑选择';

  @override
  String get coverChoose => '选择封面';

  @override
  String get coverReset => '恢复自动封面';

  @override
  String get coverRemove => '移除';

  @override
  String get coverSaveAs => '另存为';

  @override
  String get coverFromPlaylist => '本歌单';

  @override
  String get allAlbums => '全部专辑';

  @override
  String get noArtwork => '暂无可选封面';

  @override
  String get coverLoadError => '无法读取封面，请选择 PNG 或 JPEG 图片';

  @override
  String get coverSaveError => '无法保存封面，请重新选择位置';

  @override
  String get coverSaved => '封面已保存';

  @override
  String get editTags => '编辑歌曲信息';

  @override
  String get editBatch => '批量编辑';

  @override
  String get tagTitle => '歌名';

  @override
  String get tagArtist => '艺人';

  @override
  String get tagAlbum => '专辑';

  @override
  String get tagBasics => '基本信息';

  @override
  String get tagFile => '文件信息';

  @override
  String get tagLyrics => '歌词';

  @override
  String get tagNumbering => '自动编号';

  @override
  String get tagPreview => '修改预览';

  @override
  String get tagMixed => '多个值';

  @override
  String get tagKeep => '保持原值';

  @override
  String tagUndo(String field) {
    return '撤销$field的修改';
  }

  @override
  String tagClear(String field) {
    return '清空$field';
  }

  @override
  String get tagCleared => '清空';

  @override
  String get tagImportLyrics => '导入歌词';

  @override
  String get tagClearLyrics => '清空歌词';

  @override
  String get tagEmbeddedLyrics => '内嵌歌词';

  @override
  String get tagLyricsError => '无法读取歌词，请选择 LRC 或 TXT 文件';

  @override
  String get tagStart => '起始编号';

  @override
  String tagSaving(int current, int total) {
    return '正在保存 $current / $total';
  }

  @override
  String tagSaved(int count) {
    return '已更新 $count 首歌曲';
  }

  @override
  String tagOpening(int current, int total) {
    return '正在读取 $current / $total';
  }

  @override
  String get tagUnsupported => '此文件暂不支持编辑';

  @override
  String get tagReadOnly => '文件为只读';

  @override
  String get tagChanged => '文件已变化，请重新打开';

  @override
  String get tagLocked => '文件被占用，请稍后重试';

  @override
  String get tagTooLarge => '文件过大，暂不支持编辑';

  @override
  String get tagInvalid => '请检查标签内容';

  @override
  String get tagFailed => '无法保存，请重试';

  @override
  String get tagLoadFailure => '无法读取文件';

  @override
  String tagPartial(int count) {
    return '有 $count 首未保存';
  }

  @override
  String get tagYearHint => '四位年份';

  @override
  String get tagNumberError => '请输入 1 至 999999 的整数';

  @override
  String get tagEmpty => '无';

  @override
  String get tagNewCover => '新封面';

  @override
  String get tagArtwork => '封面';

  @override
  String tagNotEditable(int count) {
    return '$count 首无法编辑';
  }

  @override
  String get tagRefreshFailed => '文件已保存，曲库需要重新扫描';

  @override
  String get tagStopAfterCurrent => '保存当前歌曲后停止';

  @override
  String get favoriteOrder => '收藏顺序';

  @override
  String get tagInOrder => '按歌单顺序编号';

  @override
  String get tagInList => '按列表顺序编号';

  @override
  String get tagUnchanged => '未修改';

  @override
  String get tagSame => '不变';

  @override
  String tagChangeCount(int count) {
    return '$count 项';
  }

  @override
  String tagPlanned(int count, int fields) {
    return '将修改 $count 首 · $fields 项';
  }

  @override
  String get tagDone => '已保存';

  @override
  String get tagOriginalCover => '原封面';

  @override
  String tagInvalidField(String field) {
    return '请检查$field';
  }

  @override
  String tagValueTooLong(String field) {
    return '$field内容过长';
  }

  @override
  String get tagSkippedOnly => '没有可编辑的歌曲';

  @override
  String get tagNumberLimit => '最后一首的编号不能超过 999999';

  @override
  String get contentLoading => '正在加载';

  @override
  String get onWindowClose => '关闭窗口时';

  @override
  String get closeHelp => '点击关闭按钮或按 Alt + F4';

  @override
  String get closeAlwaysAsk => '每次询问';

  @override
  String get closeToTray => '最小化到托盘';

  @override
  String get exitApplication => '退出应用';

  @override
  String get closePromptTitle => '关闭 Shizuku';

  @override
  String get rememberClose => '记住我的选择';

  @override
  String get noSystemTray => '托盘暂不可用';

  @override
  String get trayOpen => '打开 Shizuku';

  @override
  String get trayExit => '退出';

  @override
  String get trayPaused => '已暂停';

  @override
  String get trayCompleted => '播放结束';

  @override
  String get behaviorSaveError => '无法保存设置';

  @override
  String get globalShortcuts => '全局快捷键';

  @override
  String get keyOccupied => '快捷键不可用，请换一个组合';

  @override
  String get keyDuplicate => '已用于其他操作';

  @override
  String get keyInvalid => '请使用 Ctrl 或 Alt 搭配字母、数字、方向键或功能键';

  @override
  String get keyUnset => '未设置';

  @override
  String get globalShortcutHelp => '切换到其他应用后也能使用';

  @override
  String get keyRecordHelp => '退格键清除，Esc 取消';

  @override
  String get globalShortcutActions => '快捷操作';

  @override
  String get togglePlayback => '播放 / 暂停';

  @override
  String get volumeLouder => '增大音量';

  @override
  String get volumeQuieter => '减小音量';

  @override
  String get toggleWindow => '显示 / 隐藏窗口';

  @override
  String get recordShortcut => '请按组合键';

  @override
  String get clearShortcuts => '全部清除';

  @override
  String get r7CoverColor => '封面取色';

  @override
  String get r7CoverColorHelp => '用于播放页、迷你和全屏播放器';

  @override
  String get r7InterfaceFont => '界面字体';

  @override
  String get r7FontDefault => '系统默认';

  @override
  String get r7FontFollow => '跟随界面';

  @override
  String get r7FontYahei => '微软雅黑';

  @override
  String get r7FontDengxian => '等线';

  @override
  String get r7FontSimsun => '宋体';

  @override
  String get r7FontKaiti => '楷体';

  @override
  String get r7LyricStyle => '歌词样式';

  @override
  String get r7Font => '字体';

  @override
  String get r7FontSize => '字号';

  @override
  String get r7FontWeight => '字重';

  @override
  String get r7LineSpacing => '行距';

  @override
  String get r7Alignment => '对齐方式';

  @override
  String get r7AlignLeft => '左对齐';

  @override
  String get r7AlignCenter => '居中';

  @override
  String get r7AlignRight => '右对齐';

  @override
  String get r7PreviewBefore => '我又翻到那一页';

  @override
  String get r7PreviewActive => '你在明信片背面画的那片海，直到今天还没有退潮';

  @override
  String get r7PreviewAfter => '我试着沿虚线对折';

  @override
  String get r7ResetLyricStyle => '恢复默认';

  @override
  String get r7AppearanceSaveFailed => '无法保存外观设置';

  @override
  String get r7MiniPlayer => '迷你播放器';

  @override
  String get r7Fullscreen => '全屏播放';

  @override
  String get r7ExitFullscreen => '退出全屏';

  @override
  String get r7ShowVolume => '调节音量';

  @override
  String get r7ShowTransport => '返回播放控制';

  @override
  String get r7PinMini => '窗口置顶';

  @override
  String get r7UnpinMini => '取消置顶';

  @override
  String get previousAlbum => '上一张专辑';

  @override
  String get nextAlbum => '下一张专辑';

  @override
  String get showAlbumGrid => '仅看封面网格';

  @override
  String get showAlbumShelf => '显示黑胶唱片';

  @override
  String get albumTracks => '专辑曲目';

  @override
  String get savedAlbums => '收藏专辑';

  @override
  String get favoriteActions => '收藏操作';

  @override
  String get openAlbum => '查看专辑';

  @override
  String get openGenre => '查看流派';

  @override
  String get chooseGenre => '选择流派';
}
