import 'package:code_assets/code_assets.dart';

/// The native asset IDs stay stable across platforms. Only the bundled filenames
/// vary, so the same @Native declarations resolve against each desktop ABI.
final class BassLibrary {
  const BassLibrary({
    required this.asset,
    required this.sourcePath,
    required this.archiveSha,
    required this.entry,
    required this.librarySha,
    this.sliceSha,
  });

  final String asset;
  final String sourcePath;
  final String archiveSha;
  final String entry;
  final String librarySha;
  final String? sliceSha;

  String get archive => sourcePath.split('/').last;
  String get name => entry.split('/').last;
}

List<BassLibrary> bassLibraries(OS os, Architecture arch) =>
    switch ((os, arch)) {
      (OS.windows, Architecture.x64) => _windows,
      (OS.linux, Architecture.x64 || Architecture.arm64) => _linux(arch),
      (OS.macOS, Architecture.x64 || Architecture.arm64) => _macOS(arch),
      _ => throw UnsupportedError('No pinned BASS libraries for $os $arch.'),
    };

const _windows = [
  BassLibrary(
    asset: 'bass.dll',
    sourcePath: '/files/bass24.zip',
    archiveSha:
        '3a03ec9a33d0f4f9d167660da51c8bb1432e8977496995455ab137277d69636e',
    entry: 'x64/bass.dll',
    librarySha:
        'febb2cf1882d554c3a958280777da0b69f07de6e262df271de11c56e4a54afd4',
  ),
  BassLibrary(
    asset: 'bass_fx.dll',
    sourcePath: '/files/z/0/bass_fx24.zip',
    archiveSha:
        'a4baf602865941963127acb15ed12627d108189f99c2757970432ae7da0366cd',
    entry: 'x64/bass_fx.dll',
    librarySha:
        'a6e1847eef52d882b4137af514d834c2e220daceb417c821d1e502fb7a34c84a',
  ),
];

List<BassLibrary> _linux(Architecture arch) {
  final arm = arch == Architecture.arm64;
  final directory = arm ? 'aarch64' : 'x86_64';
  return [
    BassLibrary(
      asset: 'bass.dll',
      sourcePath: '/files/bass24-linux.zip',
      archiveSha:
          '9bf723dbf750d665c14cfc099f96a056483dc35de6850d2df76af8b640435ca9',
      entry: 'libs/$directory/libbass.so',
      librarySha: arm
          ? 'a05ba3afc880b03f36db8dea50fd1d912cacf2a2c85d785fbaef020f5a93adb2'
          : 'bd0841d0c14f25065a16192be07c20b045e384199a86a00892cc3864474dbc51',
    ),
    BassLibrary(
      asset: 'bass_fx.dll',
      sourcePath: '/files/z/0/bass_fx24-linux.zip',
      archiveSha:
          '1ee97610bc2768357c4c344c0d7a058ac95edf51804c391fdcf7644762bd413b',
      entry: 'libs/$directory/libbass_fx.so',
      librarySha: arm
          ? '7bc424672048e6cb8e44a3e0b5da984ad7996cf77fa4d3e47808bca3c7e793e8'
          : '63a41ba9627d4577874fd8f241789834ad058f4ef3bac930bf9bbce54b4cedba',
    ),
  ];
}

List<BassLibrary> _macOS(Architecture arch) => [
  BassLibrary(
    asset: 'bass.dll',
    sourcePath: '/files/bass24-osx.zip',
    archiveSha:
        'dfadd6238896b02b144b2870655fb9ee2445fc84d5c00f7e1c56faf9343ce59c',
    entry: 'libbass.dylib',
    librarySha:
        'e81fb7b4d0009ba6343fbfcd840620704dcb840686d405b9734cd37150d31974',
    sliceSha: arch == Architecture.arm64
        ? '349832b186a87fb53767b9e2bfecea5c02308bd1527e8b39fe98e913f5b17928'
        : 'b572fd8015d232b96d0a9fb0589170d127b20e1e6e5627725d692c40e6da922a',
  ),
  BassLibrary(
    asset: 'bass_fx.dll',
    sourcePath: '/files/z/0/bass_fx24-osx.zip',
    archiveSha:
        'eb9e496da229cdd73dc51d16c7e3fd17c7400a8125c2be2feb88eee1ac68dc68',
    entry: 'libbass_fx.dylib',
    librarySha:
        '82aa99a433d9e86de7ecbbd65599b2ffe9befebcd420d6368ef3bd1d33e418fe',
    sliceSha: arch == Architecture.arm64
        ? '7cd4ac683d22d19acfadc5399448d642bcc8f2f71d9e83a862b368d02c6e7756'
        : '92fe8ceaa964dc4af18d5699e42c66031dbfd3f89887097629e1b7231770f4c6',
  ),
];
