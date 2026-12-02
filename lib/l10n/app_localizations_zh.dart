// Flutter 3.50 generates legacy delegates; the app supplies Material UI delegates.
// ignore_for_file: deprecated_member_use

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
}
