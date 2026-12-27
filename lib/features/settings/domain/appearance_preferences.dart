enum AppLanguage { system, zh, en, ja }

enum AppAccent { lilac, rose, sea, amber, system }

enum InterfaceFont { system, yahei, dengxian, simsun }

enum LyricFont { inherit, yahei, dengxian, simsun, kaiti }

enum LyricAlignment { left, center, right }

class LyricStyle {
  const LyricStyle({
    this.font = LyricFont.inherit,
    this.size = 28,
    this.weight = 600,
    this.spacingTenths = 19,
    this.alignment = LyricAlignment.left,
  });

  final LyricFont font;
  final int size;
  final int weight;
  final int spacingTenths;
  final LyricAlignment alignment;

  LyricStyle copyWith({
    LyricFont? font,
    int? size,
    int? weight,
    int? spacingTenths,
    LyricAlignment? alignment,
  }) => LyricStyle(
    font: font ?? this.font,
    size: size ?? this.size,
    weight: weight ?? this.weight,
    spacingTenths: spacingTenths ?? this.spacingTenths,
    alignment: alignment ?? this.alignment,
  );
}

typedef AppearancePreferences = ({
  AppLanguage language,
  InterfaceFont font,
  bool coverColor,
  AppAccent accent,
  bool reduceMotion,
  LyricStyle lyrics,
});

const defaultAppearance = (
  language: AppLanguage.system,
  font: InterfaceFont.system,
  coverColor: true,
  accent: AppAccent.lilac,
  reduceMotion: false,
  lyrics: LyricStyle(),
);
