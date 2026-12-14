// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get appName => 'Shizuku';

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
  String get personalization => '个性化';

  @override
  String get playbackSettings => '播放';

  @override
  String get themeHelp => '选择明暗外观，主题色跟随 Windows';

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
  String get audioOutputFailed => '无法输出';

  @override
  String get audioBackendUnavailable => '无法启动';

  @override
  String get trackActions => '歌曲操作';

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
    return '跳转至 $time';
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
}
