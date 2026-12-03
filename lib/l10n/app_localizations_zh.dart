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
  String get aboutApp => '关于 Shizuku';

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
  String get musicSources => '音乐来源';

  @override
  String get songs => '歌曲';

  @override
  String get folders => '文件夹';

  @override
  String trackCount(int count) {
    return '$count 首歌曲';
  }

  @override
  String get stoppingScan => '正在停止扫描';

  @override
  String scanningFiles(int count) {
    return '正在扫描，已检查 $count 个文件和文件夹';
  }

  @override
  String get stopScan => '停止';

  @override
  String get scanAgain => '重新扫描';

  @override
  String get resumeScan => '继续扫描';

  @override
  String get scanIssues => '扫描中遇到的问题（最多显示 100 项）';

  @override
  String get skippedFile => '已跳过链接或尚未下载的文件';

  @override
  String get unreadableMetadata => '无法完整读取歌曲信息';

  @override
  String get emptySourcesTitle => '从一个文件夹开始';

  @override
  String get emptySources => '从左侧导入文件夹，在这里查看扫描状态';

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
  String get overlappingSource => '这个文件夹与已添加的音乐来源重叠，请选择其他文件夹';

  @override
  String get folderSelectionFailed => '无法选择文件夹，请重新导入';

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
  String get newerLibrarySchema => '此音乐库由更新版本创建，请使用更新版本的 Shizuku 打开';

  @override
  String get scanInterrupted => '上次扫描未完成，可继续扫描';

  @override
  String get nowPlaying => '正在播放';

  @override
  String get openNowPlaying => '打开正在播放';

  @override
  String get backToLibrary => '返回';

  @override
  String get chooseTrack => '选择歌曲';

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
  String get audioFileUnavailable => '找不到歌曲文件，请检查文件位置或设备连接后重试';

  @override
  String get audioInvalid => '无法读取这首歌曲，请检查文件是否完整';

  @override
  String get audioOutputFailed => '声音输出中断，请检查音频设备后重试';

  @override
  String get audioBackendUnavailable => '暂时无法启动播放，请重试';

  @override
  String get audioPlaybackFailed => '播放中断，请重试';
}
