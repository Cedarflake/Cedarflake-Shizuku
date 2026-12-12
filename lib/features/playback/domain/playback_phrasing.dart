/// Local measurements from a single bounded window of the recording.
class PlaybackPhrasing {
  const PlaybackPhrasing(this.frames, {this.start = 0});

  static const framesPerSecond = 50;
  final double start;
  final List<PhraseFrame> frames;

  PhraseFrame? at(double seconds) {
    final offset = (seconds - start) * framesPerSecond;
    if (!offset.isFinite || offset < 0 || offset >= frames.length) return null;
    final i = offset.floor();
    if (i + 1 == frames.length) return frames[i];
    return frames[i].interpolate(frames[i + 1], offset - i);
  }
}

/// Density is measured in note attacks per second. Other values are normalized.
class PhraseFrame {
  const PhraseFrame({
    required this.music,
    required this.density,
    required this.contrast,
    required this.contour,
    required this.run,
    required this.articulation,
    required this.note,
    required this.bass,
    required this.lull,
    required this.strikes,
  });

  final double music;
  final double density;
  final double contrast;
  final double contour;
  final double run;
  final double articulation;
  final double note;
  final double bass;
  final double lull;
  final double strikes;

  PhraseFrame interpolate(PhraseFrame other, double t) {
    double blend(double a, double b) => a + t * (b - a);
    return PhraseFrame(
      music: blend(music, other.music),
      density: blend(density, other.density),
      contrast: blend(contrast, other.contrast),
      contour: blend(contour, other.contour),
      run: blend(run, other.run),
      articulation: blend(articulation, other.articulation),
      note: blend(note, other.note),
      bass: blend(bass, other.bass),
      lull: blend(lull, other.lull),
      strikes: blend(strikes, other.strikes),
    );
  }
}
