// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Japanese (`ja`).
class AppLocalizationsJa extends AppLocalizations {
  AppLocalizationsJa([String locale = 'ja']) : super(locale);

  @override
  String get settingsCategories => '設定のカテゴリ';

  @override
  String get settingsAudioShort => '音響';

  @override
  String get settingsAppearanceAndLyrics => '外観と歌詞';

  @override
  String get settingsSyncShort => '同期';

  @override
  String get settingsWindowShort => 'ウィンドウ';

  @override
  String get settingsGapless => 'ギャップレス再生';

  @override
  String get settingsEqualizerOff => 'オフ';

  @override
  String get settingsAccent => 'テーマカラー';

  @override
  String get settingsAccentLilac => 'ライラック';

  @override
  String get settingsAccentRose => '桜';

  @override
  String get settingsAccentSea => 'ターコイズ';

  @override
  String get settingsAccentAmber => '琥珀';

  @override
  String get settingsReduceMotion => 'アニメーションを減らす';

  @override
  String get appName => 'Shizuku';

  @override
  String get updatesTitle => 'アプリの更新';

  @override
  String get updateInstalled => 'インストール版';

  @override
  String get updatePortable => 'ポータブル版';

  @override
  String get updateSystem => '更新は Windows が管理します';

  @override
  String get updateCheck => '更新を確認';

  @override
  String get updateAutomatic => '更新を自動で確認';

  @override
  String get updateAutomaticHelp =>
      '1 日 1 回 GitHub を確認し、新しいバージョンがある場合はダウンロード前に通知します。';

  @override
  String get updateChecking => '更新を確認中…';

  @override
  String get updateCurrent => '最新バージョンです';

  @override
  String updateAvailable(String version) {
    return 'Shizuku $version が利用できます';
  }

  @override
  String updateDownloading(int percent) {
    return '更新をダウンロード中 · $percent%';
  }

  @override
  String updateReady(String version) {
    return '$version の検証が完了しました。再起動すると更新されます。';
  }

  @override
  String get updateRestarting => '再起動の準備中…';

  @override
  String get updateDownload => 'ダウンロード';

  @override
  String get updateRestart => '再起動して更新';

  @override
  String get updateCancel => 'キャンセル';

  @override
  String get updateFailed => '前回の更新が完了しませんでした。もう一度確認してください。';

  @override
  String updateDone(String version) {
    return '$version に更新しました';
  }

  @override
  String get updateNetworkError => '更新を取得できません。接続を確認して再試行してください。';

  @override
  String get updateInvalid => '更新の検証に失敗しました。もう一度更新を確認してください。';

  @override
  String get updatePreferencesError => '更新設定を保存できませんでした。再試行してください。';

  @override
  String get updateBusy => 'ライブラリの処理が完了してから再試行してください。';

  @override
  String get updateHandoffError => '更新を開始できません。もう一度更新を確認してください。';

  @override
  String get appDescription => 'ローカル音楽プレーヤー';

  @override
  String get settingsAbout => 'Shizuku について';

  @override
  String get settingsVersion => 'バージョン';

  @override
  String get openSourceLicenses => 'オープンソースライセンス';

  @override
  String get openSourceLicensesHelp => 'Shizuku で使用しているオープンソースソフトウェアとライセンスを確認';

  @override
  String get settingsPlaybackAndEffects => '再生と音響効果';

  @override
  String get settingsOutputAndSync => '出力と同期';

  @override
  String get settingsAppearance => '外観';

  @override
  String get settingsWindowAndShortcuts => 'ウィンドウとショートカット';

  @override
  String get settingsLanguage => '表示言語';

  @override
  String get settingsLanguageHelp => '曲の情報と歌詞は原文のまま表示します';

  @override
  String get languageSystem => 'システムに従う';

  @override
  String get languageChinese => '简体中文';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageJapanese => '日本語';

  @override
  String get playbackRate => '再生速度';

  @override
  String get resetPlaybackRate => '標準速度に戻す';

  @override
  String get playbackPitch => '速度変更時の音程';

  @override
  String get preservePitch => '音程を維持';

  @override
  String get preservePitchHelp => '再生速度を変えても元の音程を保ちます';

  @override
  String get followRate => '速度に合わせる';

  @override
  String get followRateHelp => '再生速度を上げると音程が上がり、下げると音程が下がります';

  @override
  String get seekBack15 => '15秒戻る';

  @override
  String get seekForward15 => '15秒進む';

  @override
  String get morePlayback => 'その他の再生オプション';

  @override
  String get audioOutputDevice => '出力デバイス';

  @override
  String get outputAutomatic => 'システム既定';

  @override
  String get outputDisconnected => '切断済み';

  @override
  String get outputUnidentified => 'システムの出力先を特定できません。波形を調整するにはデバイスを選択してください。';

  @override
  String outputFallback(String name) {
    return '一時的にシステム既定を使用中 · $name';
  }

  @override
  String get outputReconnect => '切断時はシステム既定に切り替え、再接続時に自動で戻します';

  @override
  String get crossfadeTitle => 'クロスフェード';

  @override
  String get crossfadeHelp => '再生中の曲をフェードアウトしながら、次の曲をフェードインします';

  @override
  String get crossfadeDuration => 'フェード時間';

  @override
  String get crossfadePending => '一時停止時または曲の切り替え時に反映されます';

  @override
  String get loudnessMode => '音量の均一化';

  @override
  String get loudnessHelp => 'ReplayGain タグに基づいて音量を調整します';

  @override
  String get loudnessOff => 'オフ';

  @override
  String get loudnessAuto => '自動';

  @override
  String get loudnessTrack => '曲ごと';

  @override
  String get loudnessAlbum => 'アルバムごと';

  @override
  String get equalizerHelp => '周波数帯域、プリアンプ、プリセットを調整';

  @override
  String get r8Equalizer => 'イコライザー';

  @override
  String get r8EqEnable => 'イコライザーを有効にする';

  @override
  String get r8EqPreset => 'プリセット';

  @override
  String get r8EqFlat => 'フラット';

  @override
  String get r8EqPop => 'ポップ';

  @override
  String get r8EqRock => 'ロック';

  @override
  String get r8EqElectronic => 'エレクトロニック';

  @override
  String get r8EqClassical => 'クラシック';

  @override
  String get r8EqJazz => 'ジャズ';

  @override
  String get r8EqVocal => 'ボーカル強調';

  @override
  String get r8EqBass => '低音強調';

  @override
  String get r8EqTreble => '高音強調';

  @override
  String get r8EqCustom => 'カスタム';

  @override
  String get r8EqAdvanced => '詳細設定';

  @override
  String get r8EqPreamp => 'プリアンプゲイン';

  @override
  String get r8EqRange => '調整範囲を広げる';

  @override
  String get r8EqRangeRequired => 'ゲインが ±6 dB の範囲を超えたため、±12 dB まで広げました';

  @override
  String get r8EqAutoPreamp => 'プリアンプの自動補正';

  @override
  String r8EqCompensation(String gain) {
    return '現在の補正量 $gain dB';
  }

  @override
  String get r8EqProtect => 'クリッピングを自動で防ぐ';

  @override
  String get r8EqByDevice => '出力デバイスごとに設定を記憶する';

  @override
  String get r8EqSaved => 'カスタムプリセット';

  @override
  String get r8EqSaveAs => '新規プリセットとして保存';

  @override
  String get r8EqPresetName => 'プリセット名';

  @override
  String get r8EqPresetExists => 'この名前はすでに使われています';

  @override
  String get r8EqRename => '名前を変更';

  @override
  String get r8EqOverwrite => '現在の設定で上書き';

  @override
  String get r8EqDelete => '削除';

  @override
  String r8EqConfirmDelete(String name) {
    return 'プリセット「$name」を削除しますか？';
  }

  @override
  String r8EqConfirmOverwrite(String name) {
    return '「$name」を現在の設定で上書きしますか？';
  }

  @override
  String get r8EqActions => 'プリセットの操作';

  @override
  String get r8EqReset => 'リセット';

  @override
  String get minimizeWindow => '最小化';

  @override
  String get maximizeWindow => '最大化';

  @override
  String get restoreWindow => '元のサイズに戻す';

  @override
  String get closeWindow => '閉じる';

  @override
  String get closeFailed => 'ウィンドウを閉じられません。もう一度お試しください';

  @override
  String get retry => '再試行';

  @override
  String get navigation => 'ナビゲーションを開く';

  @override
  String get importFolder => 'フォルダを追加';

  @override
  String get library => 'ライブラリ';

  @override
  String get settings => '設定';

  @override
  String get theme => 'アプリのテーマ';

  @override
  String get themeSystem => 'システムに従う';

  @override
  String get themeLight => 'ライト';

  @override
  String get themeDark => 'ダーク';

  @override
  String get themeSaveFailed => 'テーマを保存できません';

  @override
  String get waveSync => '波形の同期';

  @override
  String get waveSyncByDevice => 'デバイスごとに調整値を保存します';

  @override
  String get waveBluetoothHint => 'Bluetooth イヤホンで音が遅れる場合は、波形を音に合わせて調整できます';

  @override
  String get waveCalibrate => '調整する';

  @override
  String get waveNoOutput => '出力デバイスがありません';

  @override
  String get waveNoDelay => '遅延補正なし';

  @override
  String waveDelay(int ms) {
    return '$ms ms 遅らせる';
  }

  @override
  String get waveDelayLabel => '波形の遅延';

  @override
  String waveMilliseconds(int ms) {
    return '$ms ms';
  }

  @override
  String get waveEarlier => '5ミリ秒早める';

  @override
  String get waveLater => '5ミリ秒遅らせる';

  @override
  String get wavePreview => 'ビートを試聴';

  @override
  String get wavePausePreview => '試聴を一時停止';

  @override
  String get waveFollow => 'タップで調整';

  @override
  String get waveTap => 'タップ';

  @override
  String get waveTapHint => 'ドラムに合わせてクリックするか、スペースキーを押してください';

  @override
  String waveProgress(int count, int total) {
    return '$count / $total';
  }

  @override
  String get waveRestart => 'やり直す';

  @override
  String get waveBack => '微調整に戻る';

  @override
  String get waveReset => 'リセット';

  @override
  String get waveCancel => 'キャンセル';

  @override
  String get waveSave => '保存';

  @override
  String get waveSaveError => '保存できません。もう一度お試しください';

  @override
  String get waveMuted => 'プレーヤーはミュート中です';

  @override
  String get waveUnavailable => '試聴できません。もう一度お試しください';

  @override
  String get waveInconsistent => 'タイミングにばらつきがあります。もう一度タップで調整してください';

  @override
  String get musicSources => '音楽フォルダ';

  @override
  String get songs => '曲';

  @override
  String get folders => 'フォルダ';

  @override
  String get shortSearch => '検索';

  @override
  String albumCount(int count) {
    return '$count枚';
  }

  @override
  String artistCount(int count) {
    return '$count組';
  }

  @override
  String genreCount(int count) {
    return '$count種類';
  }

  @override
  String folderCount(int count) {
    return '$countフォルダ';
  }

  @override
  String get albums => 'アルバム';

  @override
  String get artists => 'アーティスト';

  @override
  String get genres => 'ジャンル';

  @override
  String get unknownGenre => '不明なジャンル';

  @override
  String get unknownAlbum => '不明なアルバム';

  @override
  String searchFor(String category) {
    return '$categoryを検索';
  }

  @override
  String get filterSearch => '検索結果を絞り込む';

  @override
  String get searchLibrary => 'ライブラリ全体';

  @override
  String get searchHere => '現在の範囲';

  @override
  String scopedResults(String category, String scope) {
    return '$category · $scope';
  }

  @override
  String get searchResults => '検索結果';

  @override
  String get clearSearch => '検索をクリア';

  @override
  String get emptySearch => '検索結果はありません';

  @override
  String get trySearch => '別のキーワードで検索してみてください';

  @override
  String get playAll => 'すべて再生';

  @override
  String get goBack => '戻る';

  @override
  String get moreFolders => '親フォルダ';

  @override
  String get subfolders => 'サブフォルダ';

  @override
  String get librarySort => '並べ替え';

  @override
  String get orderTitle => '曲名';

  @override
  String get orderArtist => 'アーティスト';

  @override
  String get orderAlbum => 'アルバム';

  @override
  String get orderDuration => '再生時間';

  @override
  String get orderSequence => 'ディスク番号と曲順';

  @override
  String get ascending => '昇順';

  @override
  String get descending => '降順';

  @override
  String get sortFailed => '並び順を保存できません';

  @override
  String get songMissing => '元の場所にファイルがありません';

  @override
  String get locateSource => '場所を再指定';

  @override
  String get sourceMismatch => '選択したフォルダが元の音楽フォルダと一致しません';

  @override
  String get cleanMissing => '見つからない曲を整理';

  @override
  String get cleanUnplayable => '再生できない曲を整理';

  @override
  String get seeScanIssues => 'スキャンの問題を確認';

  @override
  String confirmClean(String folder, int count) {
    return '「$folder」で見つからない$count曲をライブラリから削除しますか？\nディスク上のファイルは残ります。';
  }

  @override
  String confirmCleanUnplayable(String folder, int count) {
    return '「$folder」で再生できないファイル$count件の記録を削除しますか？\n元のファイルは残ります。ファイルに変更があれば再確認します。';
  }

  @override
  String get cleanupChanged => 'ファイルの状態が変わりました。もう一度ご確認ください';

  @override
  String get libraryCancel => 'キャンセル';

  @override
  String get libraryClean => '整理';

  @override
  String get emptyFolder => 'このフォルダにはまだ曲がありません';

  @override
  String get emptyFolderHint => '曲を追加すると自動で更新されます';

  @override
  String get libraryOrderName => '名前';

  @override
  String get folderRoot => '音楽フォルダ';

  @override
  String groupCount(int count) {
    return '$count曲';
  }

  @override
  String trackCount(int count) {
    return '$count曲';
  }

  @override
  String get stoppingScan => 'スキャンを停止しています';

  @override
  String scanningFiles(int count) {
    return 'スキャン中 · $count件';
  }

  @override
  String checkingFolder(int count) {
    return 'フォルダーを確認中 · $count件確認済み';
  }

  @override
  String reviewingIssues(int count) {
    return '再確認中 · 残り$count件';
  }

  @override
  String get reviewDone => 'スキャンの問題を再確認しました';

  @override
  String reviewRecovered(int count) {
    return '$count曲をライブラリに追加しました';
  }

  @override
  String get previewOnly => '試聴時のみ音を出す';

  @override
  String get chooseAgain => '選び直す';

  @override
  String get stopScan => '停止';

  @override
  String get scanAgain => '再スキャン';

  @override
  String get sourceActions => 'フォルダの操作';

  @override
  String get removeSource => '登録を解除';

  @override
  String get resumeScan => 'スキャンを再開';

  @override
  String get scanIssues => 'スキャンの問題';

  @override
  String get retryAllIssues => 'すべて再試行';

  @override
  String get retryingIssues => '再試行中';

  @override
  String get retryStopped => '再試行を停止しました';

  @override
  String get issueUnresolved => '未解決';

  @override
  String get issueResolved => '解決済み';

  @override
  String get noScanIssues => '今回のスキャンの問題はすべて解決しました';

  @override
  String get issuesRetried => '再試行しました';

  @override
  String get retryIssuesUnavailable => '現在は再試行できません';

  @override
  String get songInformation => '曲の情報';

  @override
  String get songGenre => 'ジャンル';

  @override
  String get releaseYear => 'リリース年';

  @override
  String get discNumber => 'ディスク番号';

  @override
  String get trackNumber => 'トラック番号';

  @override
  String get albumArtist => 'アルバムアーティスト';

  @override
  String get fileName => 'ファイル名';

  @override
  String get filePath => 'パス';

  @override
  String get fileFormat => '形式';

  @override
  String get audioCodec => 'コーデック';

  @override
  String get sampleRate => 'サンプリング周波数';

  @override
  String get audioBitrate => 'ビットレート';

  @override
  String get averageBitrate => '平均ビットレート';

  @override
  String get bitDepth => 'ビット深度';

  @override
  String get audioChannels => 'チャンネル数';

  @override
  String get fileSize => 'ファイルサイズ';

  @override
  String get songFileUnavailable => 'ファイルを読み込めないため、取得済みの情報のみ表示しています';

  @override
  String get scanCompleteWithIssues => 'スキャンが完了しました。確認が必要なファイルがあります';

  @override
  String get viewScanIssues => '確認';

  @override
  String get scanIssuesUnavailable => '現在はスキャンの問題を表示できません';

  @override
  String scanIssueCount(int count) {
    return '$count件';
  }

  @override
  String get skippedFile => 'リンクまたは未ダウンロードのファイルをスキップしました';

  @override
  String get unreadableEntry => 'ファイルまたはフォルダを読み込めません';

  @override
  String get unreadableMetadata => '曲の情報の一部を読み込めません';

  @override
  String get emptySourcesTitle => 'まずはフォルダを追加';

  @override
  String get emptySources => '左側からフォルダを追加すると、ここで音楽フォルダを管理できます';

  @override
  String get emptyLibrary => 'お気に入りの音楽を集めよう';

  @override
  String get emptyLibraryHint => '左側からフォルダを追加してください。曲のファイルは元の場所に残ります';

  @override
  String get unknownArtist => '不明なアーティスト';

  @override
  String get previousPage => '前のページ';

  @override
  String get nextPage => '次のページ';

  @override
  String get overlappingSource => '登録済みの音楽フォルダと範囲が重複しています';

  @override
  String get folderSelectionFailed => 'フォルダを選択できません。もう一度追加してください';

  @override
  String get folderUnavailable => 'フォルダにアクセスできません';

  @override
  String get scanIncomplete => 'スキャンが完了していません';

  @override
  String get scanBusy => '別のフォルダをスキャン中です';

  @override
  String get sourceLimit => '音楽フォルダの上限（128件）に達しました';

  @override
  String get libraryUnavailable => 'ライブラリを開けません。もう一度お試しください';

  @override
  String get scanRunning => 'スキャン中';

  @override
  String get scanComplete => 'スキャン完了';

  @override
  String get scanStopped => 'スキャンを停止しました。再開できます';

  @override
  String get sourceUnavailable => 'このフォルダにアクセスできません。場所やデバイスの接続を確認してから再試行してください';

  @override
  String get libraryInUse =>
      '別の Shizuku ウィンドウがライブラリを使用中です。そのウィンドウを閉じてから再試行してください';

  @override
  String get collapseNavigation => 'ナビゲーションを閉じる';

  @override
  String get newerLibrarySchema => 'このバージョンではライブラリを開けません';

  @override
  String get scanInterrupted => '前回のスキャンが完了していません。続きから再開できます';

  @override
  String get nowPlaying => '再生中';

  @override
  String get openNowPlaying => '再生画面を開く';

  @override
  String get backToLibrary => '戻る';

  @override
  String get nothingPlaying => '再生中の曲はありません';

  @override
  String get play => '再生';

  @override
  String get pause => '一時停止';

  @override
  String get replay => 'もう一度再生';

  @override
  String get volume => '音量';

  @override
  String get mute => 'ミュート';

  @override
  String get unmute => 'ミュートを解除';

  @override
  String get done => '完了';

  @override
  String get playbackPosition => '再生位置';

  @override
  String get loadingTrack => '曲を開いています';

  @override
  String get stoppingPlayback => '再生を停止しています';

  @override
  String get bufferingTrack => 'バッファリング中';

  @override
  String get audioFileUnavailable => '読み込みエラー';

  @override
  String get audioInvalid => '読み込みエラー';

  @override
  String get waitingForAudioOutput => '音声出力デバイスを待っています';

  @override
  String get noAudioOutput => '音声出力を確認してください';

  @override
  String get audioOutputFailed => '出力エラー';

  @override
  String get audioBackendUnavailable => '起動エラー';

  @override
  String get trackActions => '曲の操作';

  @override
  String get openInFinder => 'Finder で表示';

  @override
  String get finderUnavailable => 'Finder で表示できません';

  @override
  String get openInFiles => 'ファイルマネージャーで開く';

  @override
  String get filesUnavailable => 'ファイルマネージャーで開けません';

  @override
  String get openInExplorer => 'エクスプローラーで開く';

  @override
  String get explorerUnavailable => 'エクスプローラーで開けません';

  @override
  String get copySongInfo => '曲の情報をコピー';

  @override
  String get copySongTitle => '曲名をコピー';

  @override
  String get copyArtistName => 'アーティスト名をコピー';

  @override
  String get copyAlbumName => 'アルバム名をコピー';

  @override
  String get copyUnavailable => 'コピーできません';

  @override
  String get playNext => '次に再生';

  @override
  String get addToQueue => 'キューに追加';

  @override
  String get audioPlaybackFailed => '再生エラー';

  @override
  String get playbackQueue => '再生キュー';

  @override
  String get openQueue => 'キューを開く';

  @override
  String get closeQueue => 'キューを閉じる';

  @override
  String get clearQueue => 'キューをクリア';

  @override
  String get emptyQueue => 'キューは空です';

  @override
  String get locatePlayingTrack => '再生中の曲を表示';

  @override
  String get locatePlayingFolder => '曲のあるフォルダを表示';

  @override
  String get previousTrack => '前の曲';

  @override
  String get nextTrack => '次の曲';

  @override
  String get shufflePlayback => 'シャッフル再生';

  @override
  String get repeatOff => 'リピートなし';

  @override
  String get repeatAll => '全曲リピート';

  @override
  String get repeatOne => '1曲リピート';

  @override
  String get removeFromQueue => 'キューから削除';

  @override
  String get moveUp => '上へ移動';

  @override
  String get moveDown => '下へ移動';

  @override
  String get reorderTrack => 'ドラッグして並べ替え';

  @override
  String get queueUnavailable => 'キューを読み込めません';

  @override
  String get queueLimitReached => 'キューがいっぱいです';

  @override
  String get loadingQueue => 'キューを読み込み中';

  @override
  String get viewQueue => 'キューを表示';

  @override
  String skippedTracks(int count) {
    return '$count曲をスキップしました';
  }

  @override
  String queueTrackCount(int count) {
    return '$count曲';
  }

  @override
  String get lyricsUnavailable => '歌詞はありません';

  @override
  String get lyricsReadUnavailable => '歌詞を読み込めません';

  @override
  String get lyricsReturnToCurrent => '現在の行に戻る';

  @override
  String lyricsSeekTo(String time) {
    return '$timeから再生';
  }

  @override
  String get lyricsOffset => '歌詞のタイミング';

  @override
  String get secondsUnit => '秒';

  @override
  String get lyricsEarlier => '0.1秒早める';

  @override
  String get lyricsLater => '0.1秒遅らせる';

  @override
  String get lyricsResetOffset => 'リセット';

  @override
  String lyricsOffsetValue(String seconds) {
    return '補正 $seconds秒';
  }

  @override
  String get lyricsOffsetSaveFailed => '歌詞のタイミングを保存できません';

  @override
  String get lyrics => '歌詞';

  @override
  String get home => 'ホーム';

  @override
  String get favorites => 'お気に入り';

  @override
  String get playlists => 'プレイリスト';

  @override
  String get likedSongs => 'お気に入りの曲';

  @override
  String get recentPlayed => '最近再生した曲';

  @override
  String get recentAdded => '最近追加した項目';

  @override
  String listenedTo(String time) {
    return '$timeまで再生';
  }

  @override
  String get continueListening => '続きから再生';

  @override
  String get viewAll => 'すべて表示';

  @override
  String get noHistory => '再生履歴はまだありません';

  @override
  String get historyHint => 'ライブラリから曲を選んで再生してください';

  @override
  String get listenCount => '再生回数';

  @override
  String selectSong(String song) {
    return '「$song」を選択';
  }

  @override
  String deselectSong(String song) {
    return '「$song」の選択を解除';
  }

  @override
  String songsSelected(int count) {
    return '$count曲を選択中';
  }

  @override
  String get closeSelection => '選択を解除';

  @override
  String get selectAllSongs => 'すべて選択';

  @override
  String get likeSong => 'お気に入りに追加';

  @override
  String get unlikeSong => 'お気に入りから外す';

  @override
  String get saveAlbum => 'アルバムをお気に入りに追加';

  @override
  String get unsaveAlbum => 'アルバムをお気に入りから外す';

  @override
  String get addToPlaylist => 'プレイリストに追加';

  @override
  String get choosePlaylist => 'プレイリストを選択';

  @override
  String get newPlaylist => '新規プレイリスト';

  @override
  String get editPlaylist => 'プレイリストを編集';

  @override
  String get deletePlaylist => 'プレイリストを削除';

  @override
  String get playlistName => 'プレイリスト名';

  @override
  String get playlistDescription => '説明（任意）';

  @override
  String get playlistCreate => '作成';

  @override
  String get saveChanges => '保存';

  @override
  String get playlistActions => 'プレイリストの操作';

  @override
  String get removeFromPlaylist => 'プレイリストから削除';

  @override
  String get sortByDrag => 'ドラッグして並べ替え';

  @override
  String collectionHours(int hours) {
    return '$hours時間';
  }

  @override
  String collectionHoursMinutes(int hours, int minutes) {
    return '$hours時間$minutes分';
  }

  @override
  String collectionMinutes(int minutes) {
    return '$minutes分';
  }

  @override
  String collectionMinutesSeconds(int minutes, int seconds) {
    return '$minutes分$seconds秒';
  }

  @override
  String collectionSeconds(int seconds) {
    return '$seconds秒';
  }

  @override
  String deletePlaylistConfirm(String name) {
    return '「$name」を削除しますか？このプレイリストにしかない曲はライブラリからも削除されます。元のファイルは残ります。';
  }

  @override
  String playlistAdded(int count) {
    return '$count曲を追加しました';
  }

  @override
  String playlistDuplicates(int count, int duplicates) {
    return '$count曲を追加し、重複する$duplicates曲をスキップしました';
  }

  @override
  String get alreadyInPlaylist => 'すでにプレイリストにあります';

  @override
  String get playlistError => 'プレイリストを更新できません。もう一度お試しください';

  @override
  String get collectionError => 'お気に入りを更新できません。もう一度お試しください';

  @override
  String get listChanged => 'リストが更新されました。もう一度選択してください';

  @override
  String get noFavoriteSongs => 'お気に入りの曲はまだありません';

  @override
  String get noFavoriteSongsHint => '曲の横にあるハートをクリックすると追加できます';

  @override
  String get noFavoriteAlbums => 'お気に入りのアルバムはまだありません';

  @override
  String get noFavoriteAlbumsHint => 'アルバムを開いてハートをクリックすると追加できます';

  @override
  String get noPlaylists => 'プレイリストはまだありません';

  @override
  String get noPlaylistsHint => '新しく作成するか、M3U または M3U8 ファイルを読み込んでください';

  @override
  String get emptyPlaylist => 'プレイリストは空です';

  @override
  String get emptyPlaylistHint => '曲のメニューから「プレイリストに追加」を選んでください';

  @override
  String get importPlaylist => 'リストを読み込む';

  @override
  String get exportPlaylist => 'プレイリストを書き出す';

  @override
  String get playlistExported => 'プレイリストを書き出しました';

  @override
  String get relativePaths => '相対パスを使用';

  @override
  String get stoppingPlaylistImport => 'プレイリストの読み込みを停止しています';

  @override
  String get libraryBusy => 'ライブラリで別の処理が進行中です。しばらくしてからもう一度お試しください。';

  @override
  String get playlistImporting => 'プレイリストを読み込み中';

  @override
  String get playlistImportError => 'プレイリストを読み込めません。ファイルを確認してください';

  @override
  String get playlistExportError => 'プレイリストを書き出せません。保存先を選び直してください';

  @override
  String playlistImported(int count) {
    return '$count曲を読み込みました';
  }

  @override
  String playlistUnavailable(int count) {
    return '$count曲は現在利用できません';
  }

  @override
  String playlistSkipped(int count) {
    return '$count件をスキップ';
  }

  @override
  String playlistRepeated(int count) {
    return '$count曲が重複';
  }

  @override
  String get playlistOrder => 'プレイリスト順';

  @override
  String get coverPick => 'アルバムから選ぶ';

  @override
  String get coverChoose => 'カバーを選択';

  @override
  String get coverReset => '自動選択に戻す';

  @override
  String get coverRemove => '削除';

  @override
  String get coverSaveAs => '名前を付けて保存';

  @override
  String get coverFromPlaylist => 'このプレイリスト';

  @override
  String get allAlbums => 'すべてのアルバム';

  @override
  String get noArtwork => '選べるカバーがありません';

  @override
  String get coverLoadError => 'カバーを読み込めません。PNG または JPEG 画像を選択してください';

  @override
  String get coverSaveError => 'カバーを保存できません。保存先を選び直してください';

  @override
  String get coverSaved => 'カバーを保存しました';

  @override
  String get editTags => '曲の情報を編集';

  @override
  String get editBatch => '一括編集';

  @override
  String get tagTitle => '曲名';

  @override
  String get tagArtist => 'アーティスト';

  @override
  String get tagAlbum => 'アルバム';

  @override
  String get tagBasics => '基本情報';

  @override
  String get tagFile => 'ファイル情報';

  @override
  String get tagLyrics => '歌詞';

  @override
  String get tagNumbering => '自動採番';

  @override
  String get tagPreview => '変更を確認';

  @override
  String get tagMixed => '複数の値';

  @override
  String get tagKeep => '元の値を保持';

  @override
  String tagUndo(String field) {
    return '$fieldの変更を元に戻す';
  }

  @override
  String tagClear(String field) {
    return '$fieldをクリア';
  }

  @override
  String get tagCleared => 'クリア';

  @override
  String get tagImportLyrics => '歌詞を読み込む';

  @override
  String get tagClearLyrics => '歌詞をクリア';

  @override
  String get tagEmbeddedLyrics => '埋め込み歌詞';

  @override
  String get tagLyricsError => '歌詞を読み込めません。LRC または TXT ファイルを選択してください';

  @override
  String get tagStart => '開始番号';

  @override
  String tagSaving(int current, int total) {
    return '保存中 $current / $total';
  }

  @override
  String tagSaved(int count) {
    return '$count曲を更新しました';
  }

  @override
  String tagOpening(int current, int total) {
    return '読み込み中 $current / $total';
  }

  @override
  String get tagUnsupported => 'このファイルの編集には対応していません';

  @override
  String get tagReadOnly => '読み取り専用のファイルです';

  @override
  String get tagChanged => 'ファイルが変更されました。開き直してください';

  @override
  String get tagLocked => 'ファイルは使用中です。しばらくしてから再試行してください';

  @override
  String get tagTooLarge => 'ファイルが大きすぎるため編集できません';

  @override
  String get tagInvalid => 'タグの内容を確認してください';

  @override
  String get tagFailed => '保存できません。もう一度お試しください';

  @override
  String get tagLoadFailure => 'ファイルを読み込めません';

  @override
  String tagPartial(int count) {
    return '$count曲が未保存です';
  }

  @override
  String get tagYearHint => '西暦4桁';

  @override
  String get tagNumberError => '1～999999の整数を入力してください';

  @override
  String get tagEmpty => 'なし';

  @override
  String get tagNewCover => '新しいカバー';

  @override
  String get tagArtwork => 'カバー';

  @override
  String tagNotEditable(int count) {
    return '$count曲は編集できません';
  }

  @override
  String get tagRefreshFailed => 'ファイルを保存しました。ライブラリを再スキャンしてください';

  @override
  String get tagStopAfterCurrent => 'この曲を保存してから停止';

  @override
  String get favoriteOrder => 'お気に入りに追加した順';

  @override
  String get tagInOrder => 'プレイリスト順に番号を付ける';

  @override
  String get tagInList => 'リスト順に番号を付ける';

  @override
  String get tagUnchanged => '未変更';

  @override
  String get tagSame => '変更なし';

  @override
  String tagChangeCount(int count) {
    return '$count項目';
  }

  @override
  String tagPlanned(int count, int fields) {
    return '$count曲の$fields項目を変更予定';
  }

  @override
  String get tagDone => '保存済み';

  @override
  String get tagOriginalCover => '元のカバー';

  @override
  String tagInvalidField(String field) {
    return '$fieldを確認してください';
  }

  @override
  String tagValueTooLong(String field) {
    return '$fieldが長すぎます';
  }

  @override
  String get tagSkippedOnly => '編集できる曲がありません';

  @override
  String get tagNumberLimit => '最後の曲の番号は999999以下にしてください';

  @override
  String get contentLoading => '読み込み中';

  @override
  String get onWindowClose => 'ウィンドウを閉じるとき';

  @override
  String get closeHelp => '閉じるボタンをクリックするか、Alt + F4 を押したとき';

  @override
  String get closeAlwaysAsk => '毎回確認';

  @override
  String get closeToTray => 'トレイに格納';

  @override
  String get exitApplication => 'アプリを終了';

  @override
  String get closePromptTitle => 'Shizuku を閉じる';

  @override
  String get rememberClose => 'この選択を記憶する';

  @override
  String get noSystemTray => 'トレイを利用できません';

  @override
  String get trayOpen => 'Shizuku を開く';

  @override
  String get trayExit => '終了';

  @override
  String get trayPaused => '一時停止中';

  @override
  String get trayCompleted => '再生終了';

  @override
  String get behaviorSaveError => '設定を保存できません';

  @override
  String get globalShortcuts => 'グローバルショートカット';

  @override
  String get keyOccupied => 'このショートカットは使えません。別の組み合わせをお試しください';

  @override
  String get keyDuplicate => '別の操作に割り当てられています';

  @override
  String get keyInvalid =>
      'Ctrl または Alt と、英字・数字・矢印キー・ファンクションキーのいずれかを組み合わせてください';

  @override
  String get keyUnset => '未設定';

  @override
  String get globalShortcutHelp => 'ほかのアプリを使用中でも操作できます';

  @override
  String get keyRecordHelp => 'Backspace で解除、Esc でキャンセル';

  @override
  String get globalShortcutActions => '操作';

  @override
  String get togglePlayback => '再生 / 一時停止';

  @override
  String get volumeLouder => '音量を上げる';

  @override
  String get volumeQuieter => '音量を下げる';

  @override
  String get toggleWindow => 'ウィンドウの表示 / 非表示';

  @override
  String get recordShortcut => 'キーを同時押し';

  @override
  String get clearShortcuts => 'すべて解除';

  @override
  String get r7CoverColor => 'カバーの色を使う';

  @override
  String get r7CoverColorHelp => '再生画面、ミニプレーヤー、全画面表示に適用します';

  @override
  String get r7InterfaceFont => '画面のフォント';

  @override
  String get r7FontDefault => 'システム既定';

  @override
  String get r7FontFollow => '画面と同じ';

  @override
  String get r7FontYahei => 'Microsoft YaHei';

  @override
  String get r7FontDengxian => 'DengXian';

  @override
  String get r7FontSimsun => 'SimSun';

  @override
  String get r7FontKaiti => 'KaiTi';

  @override
  String get r7LyricStyle => '歌詞スタイル';

  @override
  String get r7Font => 'フォント';

  @override
  String get r7FontSize => '文字サイズ';

  @override
  String get r7FontWeight => '文字の太さ';

  @override
  String get r7LineSpacing => '行間';

  @override
  String get r7Alignment => '配置';

  @override
  String get r7AlignLeft => '左揃え';

  @override
  String get r7AlignCenter => '中央揃え';

  @override
  String get r7AlignRight => '右揃え';

  @override
  String get r7PreviewBefore => 'またあのページを開いた';

  @override
  String get r7PreviewActive => '君が絵はがきの裏に描いたあの海は、今もまだ潮が引かない';

  @override
  String get r7PreviewAfter => '点線に沿って二つに折ってみた';

  @override
  String get r7ResetLyricStyle => '初期設定に戻す';

  @override
  String get r7AppearanceSaveFailed => '外観の設定を保存できません';

  @override
  String get r7MiniPlayer => 'ミニプレーヤー';

  @override
  String get r7Fullscreen => '全画面再生';

  @override
  String get r7ExitFullscreen => '全画面表示を終了';

  @override
  String get r7ShowVolume => '音量を調整';

  @override
  String get r7ShowTransport => '再生操作に戻る';

  @override
  String get r7PinMini => '常に最前面に表示';

  @override
  String get r7UnpinMini => '最前面表示を解除';

  @override
  String get previousAlbum => '前のアルバム';

  @override
  String get nextAlbum => '次のアルバム';

  @override
  String get showAlbumGrid => 'カバーのみ表示';

  @override
  String get showAlbumShelf => 'レコードを表示';

  @override
  String get albumTracks => 'アルバムの曲';

  @override
  String get savedAlbums => 'お気に入りのアルバム';

  @override
  String get favoriteActions => 'お気に入りの操作';

  @override
  String get openAlbum => 'アルバムを見る';

  @override
  String get openGenre => 'ジャンルを見る';

  @override
  String get chooseGenre => 'ジャンルを選択';
}
