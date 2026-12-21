import 'package:pub_semver/pub_semver.dart';

enum Distribution {
  installed('MSI'),
  portable('ZIP'),
  msix('MSIX');

  const Distribution(this.label);
  final String label;
}

const updateRepository = 'Cedarflake/Cedarflake-Shizuku';
const updateIndex = 'shizuku-update-windows-x64.json';
const updateLimit = 512 * 1024 * 1024;
const engineDigest =
    '5afda331ca7c9940a17178bc9878a6acec95cd5a0a74b3e3c133fabd67b7cb1c';

final _digest = RegExp(r'^[a-f0-9]{64}$');
final _version = RegExp(
  r'^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)(?:-(alpha|beta|rc)\.([1-9]\d*))?$',
);

Version? releaseVersion(Object? value) {
  if (value is! String || value.length > 64 || !_version.hasMatch(value)) {
    return null;
  }
  final Version version;
  try {
    version = Version.parse(value);
  } on FormatException {
    return null;
  }
  if (version.major > 255 || version.minor > 255 || version.patch > 65535) {
    return null;
  }
  return version;
}

class WindowsBuild {
  const WindowsBuild(
    this.version,
    this.build,
    this.commit,
    this.run,
    this.distribution,
  );

  final Version version;
  final int build;
  final String commit;
  final int run;
  final Distribution distribution;

  String get productVersion => '${version.major}.${version.minor}.$build';
  bool get direct => distribution != Distribution.msix;

  factory WindowsBuild.parse(
    Map<String, dynamic> json, {
    Distribution? target,
  }) {
    final version = releaseVersion(json['version']);
    final build = json['build'];
    final commit = json['commit'];
    final run = json['run_id'];
    if (json['schema'] != 1 ||
        json['repository'] != updateRepository ||
        version == null ||
        json['tag'] != 'v$version' ||
        json['architecture'] != 'x64' ||
        build is! int ||
        build < 1 ||
        build > 65535 ||
        commit is! String ||
        !RegExp(r'^[a-f0-9]{40}$').hasMatch(commit) ||
        run is! int ||
        run < 0 ||
        json['channel'] !=
            (version.isPreRelease ? version.preRelease.first : 'stable')) {
      throw const FormatException('Invalid Shizuku build');
    }
    final distribution =
        target ??
        switch (json['distribution']) {
          'installed' => Distribution.installed,
          'portable' => Distribution.portable,
          'msix' => Distribution.msix,
          _ => throw const FormatException('Unknown distribution'),
        };
    return WindowsBuild(version, build, commit, run, distribution);
  }
}

class UpdateAsset {
  const UpdateAsset(this.name, this.size, this.digest);
  final String name;
  final int size;
  final String digest;

  factory UpdateAsset.parse(Map<String, dynamic> json, String expected) {
    final size = json['size'];
    final hash = json['sha256'];
    if (json['file_name'] != expected ||
        size is! int ||
        size <= 0 ||
        size > updateLimit ||
        hash is! String ||
        !_digest.hasMatch(hash)) {
      throw const FormatException('Invalid release file');
    }
    return UpdateAsset(expected, size, hash);
  }
}

class WindowsUpdate {
  const WindowsUpdate(this.target, this.asset);
  final WindowsBuild target;
  final UpdateAsset asset;

  factory WindowsUpdate.parse(
    WindowsBuild current,
    Map<String, dynamic> json,
    Version expected,
    String commit,
  ) {
    final target = WindowsBuild.parse(json, target: current.distribution);
    final attempt = json['run_attempt'];
    final inventory = json['payload_sha256'];
    if (!current.direct ||
        target.version != expected ||
        target.version <= current.version ||
        (!current.version.isPreRelease && expected.isPreRelease) ||
        target.build <= current.build ||
        target.run == 0 ||
        attempt is! int ||
        attempt < 1 ||
        inventory is! String ||
        !_digest.hasMatch(inventory) ||
        target.commit != commit ||
        json['local_changes'] != false ||
        json.containsKey('msix')) {
      throw const FormatException('Wrong build or delivery route');
    }
    final installed = target.distribution == Distribution.installed;
    final data = json[target.distribution.name];
    if (data is! Map<String, dynamic> ||
        (installed &&
            (data['product_version'] != target.productVersion ||
                data['upgrade_code'] !=
                    '{22A53233-99C6-4A97-B3E2-CDCC6D7197D5}')) ||
        (!installed && data['engine_sha256'] != engineDigest)) {
      throw const FormatException('Invalid package identity');
    }
    return WindowsUpdate(
      target,
      UpdateAsset.parse(
        data,
        installed
            ? 'Cedarflake-Shizuku-v$expected-windows-x64.msi'
            : 'CedarflakeShizuku-$expected-full.nupkg',
      ),
    );
  }
}
