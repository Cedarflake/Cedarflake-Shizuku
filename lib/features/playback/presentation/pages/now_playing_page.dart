import 'dart:math' as math;

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../app/presentation/shizuku_layout.dart';
import '../../../../app/presentation/supporting_layout.dart';
import '../../../../app/window/player_window.dart';
import '../../../../app/window/window_app_bar.dart';
import '../../application/listening/listening_controller.dart';
import '../../application/playback_controller.dart';
import '../../domain/playback_state.dart';
import '../widgets/playback_lyrics.dart';
import '../widgets/player_chrome.dart';
import '../motion/player_form_motion.dart';
import '../widgets/song_info_menu.dart';
import '../widgets/track_artwork.dart';
import '../motion/track_change_transition.dart';
import '../motion/now_playing_route.dart';

class NowPlayingPage extends StatefulWidget {
  const NowPlayingPage({
    required this.controller,
    required this.onPlayFrom,
    required this.onBack,
    required this.backFocus,
    this.listening,
    this.nativeRegions = true,
    this.supportingPanel,
    this.onCloseQueue,
    this.artworkHeroTag,
    super.key,
  });
  final PlaybackController controller;
  final ValueChanged<Duration> onPlayFrom;
  final ListeningController? listening;
  final VoidCallback onBack;
  final FocusNode backFocus;
  final bool nativeRegions;
  final Widget? supportingPanel;
  final VoidCallback? onCloseQueue;
  final Object? artworkHeroTag;

  @override
  State<NowPlayingPage> createState() => _NowPlayingPageState();
}

class _NowPlayingPageState extends State<NowPlayingPage> {
  static const _maximumArtworkSize = 520.0;
  // Keep the offset dialog and scroll state when the cover layout changes.
  final _lyricsKey = GlobalKey();
  PlaybackTrack? _track;

  @override
  void initState() {
    super.initState();
    _track = widget.controller.snapshot.track;
    widget.controller.addListener(_updateTrack);
  }

  @override
  void didUpdateWidget(NowPlayingPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_updateTrack);
      _track = widget.controller.snapshot.track;
      widget.controller.addListener(_updateTrack);
    }
  }

  void _updateTrack() {
    final track = widget.controller.snapshot.track;
    if (!identical(track, _track)) setState(() => _track = track);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_updateTrack);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.listening]),
    builder: (context, _) {
      final controller = widget.controller;
      final listening = widget.listening;
      final track = _track;
      final details = listening?.details;
      final window = PlayerWindowScope.maybeOf(context);
      final fullscreen = window?.fullscreen ?? false;
      final solo =
          fullscreen &&
          !(listening?.loading ?? false) &&
          !(details?.lyricsUnavailable ?? false) &&
          (details?.lyrics?.trim().isEmpty ?? true);
      final strings = AppLocalizations.of(context);
      final colors = Theme.of(context).colorScheme;
      final text = Theme.of(context).textTheme;
      Widget artwork(double size) {
        final cover = TrackArtwork(
          path: track?.artworkPath,
          bytes: details?.artwork,
          loading: listening?.loading ?? false,
          size: size,
          decodeSize: _maximumArtworkSize,
        );
        return PlayerPartTransition(
          PlayerPart.artwork,
          child: widget.artworkHeroTag == null
              ? cover
              : Hero(
                  tag: widget.artworkHeroTag!,
                  curve: nowPlayingMotionCurve,
                  reverseCurve: nowPlayingMotionCurve,
                  flightShuttleBuilder: TrackArtwork.buildHeroFlight,
                  child: cover,
                ),
        );
      }

      final title = details?.title ?? track?.title ?? strings.nothingPlaying;
      final credit = details?.artist ?? track?.artist;
      final artist = credit ?? strings.unknownArtist;
      final album = details?.album ?? track?.album;
      final titleStyle = text.headlineMedium!.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: -.45,
        height: 1.32,
      );
      final artistStyle = text.bodyLarge!.copyWith(
        fontSize: 15,
        color: colors.onSurfaceVariant,
      );
      final albumStyle = text.bodyMedium!.copyWith(
        color: colors.onSurfaceVariant,
      );
      Widget songTitle(TextStyle? style) => Tooltip(
        message: title,
        excludeFromSemantics: true,
        child: SongInfoSelection(
          track: track,
          title: title,
          artist: credit,
          album: album,
          child: Text(
            title,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ),
      );
      Widget creditLine(String value, TextStyle style) => Tooltip(
        message: value,
        excludeFromSemantics: true,
        child: Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: style,
        ),
      );
      final credits = [artist, ?album].join(' · ');
      Widget information(bool stackCredits) => TrackChangeTransition(
        identity: (title, artist, album, stackCredits),
        child: SizedBox(
          width: double.infinity,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: solo
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.start,
            children: [
              songTitle(titleStyle),
              const SizedBox(height: 4),
              creditLine(stackCredits ? artist : credits, artistStyle),
              if (stackCredits && album != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: creditLine(album, albumStyle),
                ),
            ],
          ),
        ),
      );
      Size textSize(String value, TextStyle style, double width) {
        final painter = TextPainter(
          text: TextSpan(text: value, style: style),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          locale: Localizations.maybeLocaleOf(context),
          maxLines: 1,
          ellipsis: '…',
        );
        try {
          painter.layout(maxWidth: width);
          return Size(painter.maxIntrinsicWidth, painter.height);
        } finally {
          painter.dispose();
        }
      }

      ({Widget child, double coverHeight, double topInset}) record(
        double maximumCoverSize,
        BoxConstraints constraints,
        double detailsHeight,
        Widget information,
      ) {
        final width = math.min(maximumCoverSize, constraints.maxWidth);
        final gap = constraints.maxHeight < 280 ? 12.0 : 16.0;
        final coverSize = math.min(
          math.min(maximumCoverSize, width),
          math.max(48.0, constraints.maxHeight - detailsHeight - gap),
        );
        final contentHeight = coverSize + gap + detailsHeight;
        final scale = math.min(1.0, constraints.maxHeight / contentHeight);
        return (
          coverHeight: coverSize * scale,
          topInset: math.max(
            0,
            (constraints.maxHeight - contentHeight * scale) / 2,
          ),
          child: Align(
            alignment: Alignment.center,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: width,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: solo
                      ? CrossAxisAlignment.center
                      : CrossAxisAlignment.start,
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: [
                          BoxShadow(
                            color: colors.primary.withValues(alpha: .23),
                            offset: const Offset(0, 14),
                            blurRadius: 36,
                            spreadRadius: -20,
                          ),
                        ],
                      ),
                      child: artwork(coverSize),
                    ),
                    SizedBox(height: gap),
                    PlayerPartTransition(
                      PlayerPart.information,
                      child: SizedBox(
                        width: width,
                        height: detailsHeight,
                        child: ClipRect(
                          child: OverflowBox(
                            alignment: AlignmentDirectional.topStart,
                            minHeight: 0,
                            maxHeight: double.infinity,
                            child: information,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }

      Widget lyrics({double? lineAnchorY}) => ListenableBuilder(
        key: _lyricsKey,
        listenable: controller.timeline,
        builder: (context, _) {
          final state = controller.snapshot;
          return PlaybackLyrics(
            trackKey: track?.path ?? '',
            text: details?.lyrics,
            position: state.position,
            playing: state.phase == PlaybackPhase.playing,
            canSeek: state.canSeek,
            pendingSeek: state.pendingSeek,
            completedSeeks: state.completedSeeks,
            offset: listening?.offset ?? Duration.zero,
            loading: listening?.loading ?? false,
            unavailable: details?.lyricsUnavailable ?? false,
            offsetSaveFailed: listening?.offsetSaveFailed ?? false,
            lineAnchorY: lineAnchorY,
            onSeek: controller.seek,
            onPlayFrom: (position) {
              if (identical(controller.snapshot.track, track)) {
                widget.onPlayFrom(position);
              }
            },
            onOffsetChanged: (offset) {
              if (controller.snapshot.track?.path == track?.path) {
                listening?.setOffset(offset);
              }
            },
            onRetry: () => listening?.retry(),
          );
        },
      );
      Widget compactLayout(double recordHeight, double gap) {
        final size = math.min(116.0, recordHeight);
        return Column(
          children: [
            SizedBox(
              height: size,
              child: Row(
                children: [
                  artwork(size),
                  const SizedBox(width: 16),
                  Expanded(
                    child: PlayerPartTransition(
                      PlayerPart.information,
                      child: TrackChangeTransition(
                        identity: (title, artist, album),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Flexible(child: songTitle(text.titleLarge)),
                            const SizedBox(height: 4),
                            Flexible(child: creditLine(credits, albumStyle)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: gap),
            Expanded(child: lyrics()),
          ],
        );
      }

      return Material(
        color: colors.surface,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: solo ? Alignment.center : const Alignment(-.70, -.16),
              radius: .88,
              colors: [
                colors.primary.withValues(alpha: .16),
                colors.primary.withValues(alpha: 0),
              ],
            ),
          ),
          child: Column(
            children: [
              PlayerChrome(
                child: SizedBox(
                  height: windowAppBarHeight,
                  child: Stack(
                    alignment: AlignmentDirectional.centerEnd,
                    children: [
                      if (!fullscreen)
                        WindowAppBar(
                          nativeRegions: widget.nativeRegions,
                          backgroundColor: Colors.transparent,
                          title: Padding(
                            padding: EdgeInsetsDirectional.only(
                              end: window == null ? 0 : windowControlSize * 2,
                            ),
                            child: Text(
                              strings.nowPlaying,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          leading: IconButton(
                            key: const ValueKey('now-playing-back'),
                            focusNode: widget.backFocus,
                            tooltip: strings.backToLibrary,
                            onPressed: widget.onBack,
                            icon: const Icon(Symbols.arrow_back_rounded),
                          ),
                        ),
                      if (window != null)
                        Padding(
                          padding: EdgeInsetsDirectional.only(
                            start: 24,
                            end: fullscreen ? 24 : windowControlsWidth,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              IconButton(
                                key: const ValueKey('mini-player'),
                                style: IconButton.styleFrom(
                                  fixedSize: const Size.square(
                                    windowControlSize,
                                  ),
                                ),
                                tooltip: strings.r7MiniPlayer,
                                icon: const Icon(
                                  Symbols.picture_in_picture_alt_rounded,
                                ),
                                onPressed: window.enterMini,
                              ),
                              IconButton(
                                key: const ValueKey('fullscreen-player'),
                                style: IconButton.styleFrom(
                                  fixedSize: const Size.square(
                                    windowControlSize,
                                  ),
                                ),
                                tooltip: fullscreen
                                    ? strings.r7ExitFullscreen
                                    : strings.r7Fullscreen,
                                icon: Icon(
                                  fullscreen
                                      ? Symbols.fullscreen_exit_rounded
                                      : Symbols.fullscreen_rounded,
                                ),
                                onPressed: fullscreen
                                    ? window.restore
                                    : window.enterFullscreen,
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
                  child: SupportingLayout(
                    panel: widget.supportingPanel,
                    minimumContentWidth: 800,
                    onDismissOverlay: widget.onCloseQueue,
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1600),
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final textScale = MediaQuery.textScalerOf(context)
                                .scale(14);
                            final wide =
                                constraints.maxWidth >= 600 && textScale < 22;
                            final inset = wide
                                ? (constraints.maxWidth * .025).clamp(
                                    16.0,
                                    40.0,
                                  )
                                : 12.0;
                            return Padding(
                              padding: EdgeInsets.symmetric(horizontal: inset),
                              child: LayoutBuilder(
                                builder: (context, body) {
                                  final gap = wide
                                      ? (body.maxWidth * .054).clamp(24.0, 64.0)
                                      : 16.0;
                                  final recordHeight = wide || solo
                                      ? body.maxHeight
                                      : math.max(0.0, body.maxHeight - gap) *
                                            .42;
                                  final maximumCoverSize = wide || solo
                                      ? math.min(
                                          _maximumArtworkSize,
                                          body.maxHeight * (solo ? .84 : .72),
                                        )
                                      : 240.0;
                                  final recordConstraints = BoxConstraints(
                                    maxWidth: wide && !solo
                                        ? (body.maxWidth - gap) * .43
                                        : body.maxWidth,
                                    maxHeight: recordHeight,
                                  );
                                  final informationWidth = math.min(
                                    maximumCoverSize,
                                    recordConstraints.maxWidth,
                                  );
                                  final combined = textSize(
                                    credits,
                                    artistStyle,
                                    informationWidth,
                                  );
                                  final stackCredits =
                                      album != null &&
                                      combined.width > informationWidth;
                                  final detailsHeight =
                                      textSize(
                                        title,
                                        titleStyle,
                                        informationWidth,
                                      ).height +
                                      4 +
                                      (stackCredits
                                          ? textSize(
                                                  artist,
                                                  artistStyle,
                                                  informationWidth,
                                                ).height +
                                                4 +
                                                textSize(
                                                  album,
                                                  albumStyle,
                                                  informationWidth,
                                                ).height
                                          : combined.height);
                                  if (!wide &&
                                      !solo &&
                                      recordHeight < detailsHeight + 120) {
                                    return compactLayout(recordHeight, gap);
                                  }
                                  final reduceMotion =
                                      MediaQuery.disableAnimationsOf(context) ||
                                      MediaQuery.reduceMotionOf(context);
                                  return TweenAnimationBuilder<double>(
                                    tween: Tween(end: detailsHeight),
                                    duration: reduceMotion
                                        ? Duration.zero
                                        : const Duration(milliseconds: 300),
                                    curve: nowPlayingMotionCurve,
                                    child: information(stackCredits),
                                    builder: (context, height, child) {
                                      final cover = record(
                                        maximumCoverSize,
                                        recordConstraints,
                                        reduceMotion ? detailsHeight : height,
                                        child!,
                                      );
                                      if (solo) return cover.child;
                                      return Flex(
                                        direction: wide
                                            ? Axis.horizontal
                                            : Axis.vertical,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          Expanded(
                                            flex: wide ? 43 : 42,
                                            child: cover.child,
                                          ),
                                          SizedBox(
                                            width: wide ? gap : 0,
                                            height: wide ? 0 : gap,
                                          ),
                                          Expanded(
                                            flex: wide ? 57 : 58,
                                            child: lyrics(
                                              lineAnchorY: wide
                                                  ? cover.topInset +
                                                        cover.coverHeight / 2
                                                  : null,
                                            ),
                                          ),
                                        ],
                                      );
                                    },
                                  );
                                },
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
