import 'package:cedarflake_shizuku/features/updates/domain/windows_release.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pub_semver/pub_semver.dart';

void main() {
  final old = Version.parse('0.1.0-alpha.9');
  final next = Version.parse('0.1.0-alpha.10');
  final sha = 'b' * 40;
  final digest = 'a' * 64;
  WindowsBuild source(Distribution distribution) =>
      WindowsBuild(old, 9, 'c' * 40, 100, distribution);
  Map<String, dynamic> index() => {
    'schema': 1,
    'repository': updateRepository,
    'version': '$next',
    'tag': 'v$next',
    'architecture': 'x64',
    'channel': 'alpha',
    'build': 10,
    'run_id': 101,
    'run_attempt': 1,
    'payload_sha256': 'f' * 64,
    'local_changes': false,
    'commit': sha,
    'installed': <String, dynamic>{
      'upgrade_code': '{22A53233-99C6-4A97-B3E2-CDCC6D7197D5}',
      'product_version': '0.1.10',
      'file_name': 'Cedarflake-Shizuku-v$next-windows-x64.msi',
      'size': 120,
      'sha256': digest,
    },
    'portable': <String, dynamic>{
      'engine_sha256': engineDigest,
      'file_name': 'CedarflakeShizuku-$next-full.nupkg',
      'size': 58,
      'sha256': digest,
    },
  };

  test('alpha 10 follows 9, keeping Windows Installer and portable packages separate', () {
    final msi = WindowsUpdate.parse(
      source(Distribution.installed),
      index(),
      next,
      sha,
    );
    final zip = WindowsUpdate.parse(
      source(Distribution.portable),
      index(),
      next,
      sha,
    );
    expect(msi.asset.name, endsWith('.msi'));
    expect(msi.target.productVersion, '0.1.10');
    expect(zip.asset.name, endsWith('-full.nupkg'));
    expect(
      () => WindowsUpdate.parse(source(Distribution.msix), index(), next, sha),
      throwsFormatException,
    );
  });

  test('Alpha 4 can upgrade to Beta 1 with a higher Windows build', () {
    final beta = Version.parse('0.1.0-beta.1');
    final current = WindowsBuild(
      Version.parse('0.1.0-alpha.4'),
      4,
      'c' * 40,
      100,
      Distribution.installed,
    );
    final json = index()
      ..addAll({
        'version': '$beta',
        'tag': 'v$beta',
        'channel': 'beta',
        'build': 5,
      });
    (json['installed'] as Map<String, dynamic>).addAll({
      'product_version': '0.1.5',
      'file_name': 'Cedarflake-Shizuku-v$beta-windows-x64.msi',
    });
    expect(
      WindowsUpdate.parse(current, json, beta, sha).target.productVersion,
      '0.1.5',
    );
    json['channel'] = 'alpha';
    expect(
      () => WindowsUpdate.parse(current, json, beta, sha),
      throwsFormatException,
    );
  });

  test('reject unrelated or stale builds before selecting any asset', () {
    for (final bad in [
      {'build': 9},
      {'version': '0.1.0-alpha.11'},
      {'channel': 'stable'},
      {'run_id': 0},
      {'run_attempt': 0},
      {'payload_sha256': 'invalid'},
      {'local_changes': true},
      {'architecture': 'arm64'},
      {'repository': 'other/repo'},
      {'tag': 'main'},
      {'commit': 'a' * 40},
      {'msix': {}},
    ]) {
      expect(
        () => WindowsUpdate.parse(
          source(Distribution.installed),
          index()..addAll(bad),
          next,
          sha,
        ),
        throwsFormatException,
        reason: '$bad',
      );
    }
    final stable = WindowsBuild(
      Version(0, 0, 9),
      8,
      'd' * 40,
      42,
      Distribution.portable,
    );
    expect(
      () => WindowsUpdate.parse(stable, index(), next, sha),
      throwsFormatException,
    );
  });

  test('preserve the upgrade family, engine and exact package names', () {
    for (final bad in [
      {'file_name': '../test.msi'},
      {'sha256': 'x' * 64},
      {'size': updateLimit + 1},
      {'product_version': '0.1.9'},
      {'upgrade_code': 'other'},
    ]) {
      final json = index();
      (json['installed'] as Map<String, dynamic>).addAll(bad);
      expect(
        () => WindowsUpdate.parse(
          source(Distribution.installed),
          json,
          next,
          sha,
        ),
        throwsFormatException,
        reason: '$bad',
      );
    }
    final json = index();
    (json['portable'] as Map<String, dynamic>)['engine_sha256'] = digest;
    expect(
      () => WindowsUpdate.parse(source(Distribution.portable), json, next, sha),
      throwsFormatException,
    );
  });
}
