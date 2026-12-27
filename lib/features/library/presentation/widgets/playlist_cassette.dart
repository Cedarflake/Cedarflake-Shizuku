import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../../app/presentation/afterglow.dart';
import '../../../playback/application/playback_session.dart';
import '../../../playback/domain/playback_state.dart';
import '../../application/library_controller.dart';
import '../../domain/library_snapshot.dart';
import '../../domain/personal_library.dart';
import '../motion/browse_motion.dart';
import 'cassette_art.dart';
import 'collection_artwork.dart';

AfterglowTone playlistTone(int id) {
  const tones = [
    AfterglowTone.berry,
    AfterglowTone.sea,
    AfterglowTone.citrus,
    AfterglowTone.melon,
    AfterglowTone.blue,
    AfterglowTone.iris,
  ];
  return tones[(id - 1) % tones.length];
}

Duration playlistDuration(Iterable<TrackSummary> tracks) => Duration(
  milliseconds: tracks.fold<int>(
    0,
    (total, track) => total + (track.durationMs ?? 0),
  ),
);

class PlaylistCassette extends StatefulWidget {
  const PlaylistCassette({
    required this.library,
    required this.playlist,
    required this.tracks,
    required this.duration,
    required this.tooltip,
    required this.onPressed,
    this.session,
    this.caption,
    this.preview = false,
    this.replacement,
    this.reset = false,
    super.key,
  });

  static const aspectRatio = 1.8;
  static const radius = 17.0;

  final LibraryController library;
  final Playlist? playlist;
  final List<TrackSummary> tracks;
  final Duration duration;
  final String tooltip;
  final VoidCallback? onPressed;
  final PlaybackSession? session;
  final Widget? caption;
  final bool preview;
  final Uint8List? replacement;
  final bool reset;

  @override
  State<PlaylistCassette> createState() => _PlaylistCassetteState();
}

class _PlaylistCassetteState extends State<PlaylistCassette>
    with SingleTickerProviderStateMixin {
  late final _turns = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1700),
  );
  bool _hovered = false;
  bool _focused = false;
  bool _motionAllowed = false;

  bool get _highlight => _hovered || _focused;

  @override
  void initState() {
    super.initState();
    _observe(widget.session);
  }

  void _observe(PlaybackSession? session) {
    session?.addListener(_updateReels);
    session?.playback.controls.addListener(_updateReels);
  }

  void _detach(PlaybackSession? session) {
    session?.removeListener(_updateReels);
    session?.playback.controls.removeListener(_updateReels);
  }

  @override
  void didUpdateWidget(PlaylistCassette oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.session != oldWidget.session) {
      _detach(oldWidget.session);
      _observe(widget.session);
    }
    _updateReels();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motionAllowed =
        TickerMode.valuesOf(context).enabled && !reduceBrowseMotion(context);
    _updateReels();
  }

  bool get _running {
    final session = widget.session;
    final playlist = widget.playlist;
    if (session == null ||
        playlist == null ||
        session.origin != playlist.name) {
      return _highlight;
    }
    final playback = session.playback.snapshot;
    final id = playback.track?.id;
    if (id == null || !playlist.trackIds.contains(id)) return _highlight;
    // Queue origins carry a label. Don't mark two identically named playlists
    // as the source of the same song.
    final ambiguous = widget.library.snapshot.personal.playlists.any(
      (other) =>
          other.id != playlist.id &&
          other.name == playlist.name &&
          other.trackIds.contains(id),
    );
    return ambiguous ? _highlight : playback.phase == PlaybackPhase.playing;
  }

  void _updateReels() {
    if (_motionAllowed && _running) {
      if (!_turns.isAnimating) _turns.repeat();
    } else if (_turns.isAnimating) {
      _turns.stop();
    }
  }

  @override
  void dispose() {
    _detach(widget.session);
    _turns.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final playlist = widget.playlist;
    final tilt = widget.caption != null && _highlight && _motionAllowed;
    final picture = AspectRatio(
      aspectRatio: PlaylistCassette.aspectRatio,
      child: ExcludeSemantics(
        child: PlaylistArtwork(
          library: widget.library,
          playlist: playlist,
          tracks: widget.tracks,
          replacement: widget.replacement,
          reset: widget.reset,
          radius: 0,
          cassetteBuilder: (face) => TweenAnimationBuilder<double>(
            duration: _motionAllowed ? Durations.long1 : Duration.zero,
            curve: Easing.emphasizedDecelerate,
            tween: Tween(end: tilt ? 1 : 0),
            child: face,
            builder: (context, lift, child) {
              final art = CassetteArt(
                tone: playlistTone(playlist?.id ?? 1),
                duration: widget.duration,
                turns: _turns,
                lift: lift,
                focused: _focused,
                face: child!,
              );
              if (playlist == null || widget.preview) return art;
              return Hero(
                tag: ('playlist', playlist.id),
                curve: Curves.easeInOutCubicEmphasized,
                flightShuttleBuilder: CassetteArt.buildHeroFlight,
                child: art,
              );
            },
          ),
        ),
      ),
    );
    return Material(
      type: MaterialType.transparency,
      child: Tooltip(
        message: widget.tooltip,
        excludeFromSemantics: widget.caption != null,
        child: InkWell(
          onTap: widget.onPressed,
          onHover: (value) {
            setState(() => _hovered = value);
            _updateReels();
          },
          onFocusChange: (value) {
            setState(
              () => _focused =
                  value &&
                  FocusManager.instance.highlightMode ==
                      FocusHighlightMode.traditional,
            );
            _updateReels();
          },
          borderRadius: BorderRadius.circular(PlaylistCassette.radius),
          // The outgoing header can shrink to the selection bar's height
          // before its fade finishes. Let the tape fit both axes.
          child: widget.caption == null
              ? Center(heightFactor: 1, child: picture)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    picture,
                    Expanded(child: widget.caption!),
                  ],
                ),
        ),
      ),
    );
  }
}
