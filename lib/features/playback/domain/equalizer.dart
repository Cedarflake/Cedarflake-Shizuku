const _flat = <double>[0, 0, 0, 0, 0, 0, 0, 0, 0, 0];

enum EqualizerPreset {
  flat(_flat),
  pop([1, 2, 2, 0, -1, 1, 3, 2, 1, 1]),
  rock([4, 3, 0, -1, -2, 0, 2, 4, 3, 2]),
  electronic([5, 4, 1, 0, -2, 0, 1, 2, 3, 3]),
  classical([1, 0, 0, 0, 0, 0, 1, 1, 2, 1]),
  jazz([2, 1, 0, 0, -1, 0, 2, 2, 1, 0]),
  vocal([-2, -1, 0, 1, 2, 3, 4, 2, 0, -1]),
  bass([5, 4, 3, 1, 0, 0, 0, 0, 0, 0]),
  treble([0, 0, 0, 0, 0, 1, 2, 3, 4, 5]),
  custom(_flat);

  const EqualizerPreset(this.gains);
  final List<double> gains;
}

class EqualizerProfile {
  const EqualizerProfile()
    : this._(selection: 'flat', gains: _flat, custom: _flat);

  const EqualizerProfile._({
    required this.selection,
    required this.gains,
    required this.custom,
    this.enabled = false,
    this.preamp = 0,
    this.autoPreamp = true,
    this.extendedRange = false,
    this.clippingProtection = true,
  });

  static const frequencies = [
    31,
    63,
    125,
    250,
    500,
    1000,
    2000,
    4000,
    8000,
    16000,
  ];
  static const limit = 12.0;
  static const defaultRange = 6.0;

  final bool enabled;
  final String selection;
  final List<double> gains;
  final List<double> custom;
  final double preamp;
  final bool autoPreamp;
  final bool extendedRange;
  bool get needsExtendedRange => gains.any((gain) => gain.abs() > defaultRange);
  double get bandRange =>
      extendedRange || needsExtendedRange ? limit : defaultRange;
  final bool clippingProtection;

  EqualizerProfile copyWith({
    bool? enabled,
    double? preamp,
    bool? autoPreamp,
    bool? extendedRange,
    bool? clippingProtection,
  }) => EqualizerProfile._(
    selection: selection,
    gains: gains,
    custom: custom,
    enabled: enabled ?? this.enabled,
    preamp: preamp != null && preamp.isFinite
        ? preamp.clamp(-limit, limit)
        : this.preamp,
    autoPreamp: autoPreamp ?? this.autoPreamp,
    extendedRange: extendedRange ?? this.extendedRange,
    clippingProtection: clippingProtection ?? this.clippingProtection,
  );

  EqualizerProfile _curve(String id, List<double> values) => EqualizerProfile._(
    selection: id,
    gains: values,
    custom: id == EqualizerPreset.custom.name ? values : custom,
    enabled: enabled,
    preamp: preamp,
    autoPreamp: autoPreamp,
    extendedRange: extendedRange,
    clippingProtection: clippingProtection,
  );

  EqualizerProfile adjust(int band, double gain) {
    if (!gain.isFinite) return this;
    final next = List<double>.of(gains)..[band] = gain.clamp(-limit, limit);
    return _curve(
      EqualizerPreset.custom.name,
      List.unmodifiable(next),
    ).copyWith(
      enabled: true,
      // Keep the scale stable when dragging a restored boost back below 6 dB.
      extendedRange: extendedRange || needsExtendedRange,
    );
  }

  EqualizerProfile reset() => const EqualizerProfile().copyWith(
    enabled: enabled,
    preamp: preamp,
    autoPreamp: autoPreamp,
    extendedRange: extendedRange,
    clippingProtection: clippingProtection,
  );

  Map<String, Object> _toJson() => {
    'enabled': enabled,
    'selection': selection,
    'custom': custom,
    'preamp': preamp,
    'autoPreamp': autoPreamp,
    'extendedRange': extendedRange,
    'clippingProtection': clippingProtection,
  };
}

class EqualizerSettings {
  const EqualizerSettings() : this._();

  const EqualizerSettings._({
    this.global = const EqualizerProfile(),
    this.rememberByDevice = false,
    this.devices = const {},
    this.presets = const {},
  });

  final EqualizerProfile global;
  final bool rememberByDevice;
  final Map<String, EqualizerProfile> devices;
  final Map<String, List<double>> presets;

  static String savedId(String name) => 'saved/$name';

  EqualizerProfile profileFor(String? outputId) =>
      rememberByDevice ? devices[outputId] ?? global : global;

  EqualizerSettings remember(bool enabled) => EqualizerSettings._(
    global: global,
    rememberByDevice: enabled,
    devices: devices,
    presets: presets,
  );

  EqualizerSettings update(String? outputId, EqualizerProfile profile) {
    final local = rememberByDevice && outputId != null && outputId.isNotEmpty
        ? outputId
        : null;
    return EqualizerSettings._(
      global: local == null ? profile : global,
      rememberByDevice: rememberByDevice,
      devices: local != null
          ? Map.unmodifiable({...devices, local: profile})
          : devices,
      presets: presets,
    );
  }

  EqualizerSettings select(String? outputId, String id) {
    final current = profileFor(outputId);
    final next = _select(current, id, presets);
    return next == null ? this : update(outputId, next.copyWith(enabled: true));
  }

  static EqualizerProfile? _select(
    EqualizerProfile profile,
    String id,
    Map<String, List<double>> presets,
  ) {
    for (final preset in EqualizerPreset.values) {
      if (preset.name == id) {
        return profile._curve(
          id,
          preset == EqualizerPreset.custom ? profile.custom : preset.gains,
        );
      }
    }
    if (!id.startsWith('saved/')) return null;
    final gains = presets[id.substring('saved/'.length)];
    return gains == null ? null : profile._curve(id, gains);
  }

  bool containsName(String name, {String? except}) => presets.keys.any(
    (key) => key != except && key.toLowerCase() == name.trim().toLowerCase(),
  );

  EqualizerSettings saveAs(String? outputId, String name) {
    final key = name.trim();
    if (key.isEmpty || containsName(key)) return this;
    final profile = profileFor(outputId);
    return EqualizerSettings._(
      global: global,
      rememberByDevice: rememberByDevice,
      devices: devices,
      presets: Map.unmodifiable({...presets, key: profile.gains}),
    ).update(outputId, profile._curve(savedId(key), profile.gains));
  }

  EqualizerSettings overwrite(String name, List<double> gains) {
    final validated = _gains(gains);
    if (validated == null) return this;
    return _replace(name, name, validated);
  }

  EqualizerSettings rename(String name, String replacement) {
    final key = replacement.trim();
    if (key.isEmpty || containsName(key, except: name)) return this;
    return _replace(name, key, presets[name]);
  }

  EqualizerSettings delete(String name) => _replace(name, null, null);

  // Also update inactive outputs. Deleting a selected preset leaves its sound
  // intact as an editable curve instead of changing playback on reconnection.
  EqualizerSettings _replace(String name, String? key, List<double>? gains) {
    if (!presets.containsKey(name)) return this;
    EqualizerProfile revise(EqualizerProfile profile) {
      if (profile.selection != savedId(name)) return profile;
      return key == null
          ? profile._curve(EqualizerPreset.custom.name, profile.gains)
          : profile._curve(savedId(key), gains!);
    }

    return EqualizerSettings._(
      global: revise(global),
      rememberByDevice: rememberByDevice,
      devices: Map.unmodifiable(
        devices.map((id, p) => MapEntry(id, revise(p))),
      ),
      presets: Map.unmodifiable({
        for (final entry in presets.entries)
          if (entry.key != name) entry.key: entry.value else ?key: gains!,
      }),
    );
  }

  Map<String, Object> toJson() => {
    'global': global._toJson(),
    'rememberByDevice': rememberByDevice,
    'devices': devices.map((id, profile) => MapEntry(id, profile._toJson())),
    'presets': presets,
  };

  static List<double>? _gains(Object? raw) {
    if (raw is! List || raw.length != EqualizerProfile.frequencies.length) {
      return null;
    }
    final gains = <double>[];
    for (final gain in raw) {
      if (gain is! num ||
          !gain.isFinite ||
          gain.abs() > EqualizerProfile.limit) {
        return null;
      }
      gains.add(gain.toDouble());
    }
    return List.unmodifiable(gains);
  }

  factory EqualizerSettings.fromJson(Object? json) {
    if (json is! Map) return const EqualizerSettings();
    final presets = <String, List<double>>{};
    if (json['presets'] case Map entries) {
      for (final MapEntry(:key, :value) in entries.entries) {
        if (key is! String || key.trim().isEmpty) continue;
        if (_gains(value) case final gains?) presets[key] = gains;
      }
    }
    EqualizerProfile read(Object? raw) {
      const fallback = EqualizerProfile();
      if (raw is! Map) return fallback;
      final selected = raw['selection'];
      final preamp = raw['preamp'];
      if (selected is! String) return fallback;
      final custom = _gains(raw['custom']) ?? _flat;
      final base = fallback._curve(EqualizerPreset.custom.name, custom);
      return _select(base, selected, presets)?.copyWith(
            enabled: raw['enabled'] == true,
            preamp: preamp is num ? preamp.toDouble() : 0,
            autoPreamp: raw['autoPreamp'] != false,
            extendedRange: raw['extendedRange'] == true,
            clippingProtection: raw['clippingProtection'] != false,
          ) ??
          fallback;
    }

    final devices = <String, EqualizerProfile>{};
    if (json['devices'] case Map entries) {
      for (final MapEntry(:key, :value) in entries.entries) {
        if (key is String && key.isNotEmpty) devices[key] = read(value);
      }
    }
    return EqualizerSettings._(
      global: read(json['global']),
      rememberByDevice: json['rememberByDevice'] == true,
      devices: Map.unmodifiable(devices),
      presets: Map.unmodifiable(presets),
    );
  }
}
