import 'dart:convert';
import 'dart:io';

import 'package:cedarflake_shizuku/features/updates/adapters/github_updates.dart';
import 'package:cedarflake_shizuku/features/updates/application/app_updates.dart';
import 'package:cedarflake_shizuku/features/updates/domain/windows_release.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pub_semver/pub_semver.dart';

void main() {
  final current = WindowsBuild(
    Version.parse('0.1.0-alpha.2'),
    2,
    'a' * 40,
    19,
    Distribution.portable,
  );
  final data = utf8.encode('update');
  const file = 'CedarflakeShizuku-0.1.0-alpha.3-full.nupkg';
  final digest = sha256.convert(data).toString();
  final revision = 'c' * 40;
  final manifest = utf8.encode(
    jsonEncode({
      'schema': 1,
      'repository': updateRepository,
      'version': '0.1.0-alpha.3',
      'tag': 'v0.1.0-alpha.3',
      'architecture': 'x64',
      'channel': 'alpha',
      'build': 3,
      'run_id': 22,
      'run_attempt': 1,
      'payload_sha256': 'f' * 64,
      'local_changes': false,
      'commit': revision,
      'portable': {
        'engine_sha256': engineDigest,
        'file_name': file,
        'size': data.length,
        'sha256': digest,
      },
    }),
  );
  final requests = <Uri>[];
  GitHubUpdates service({
    List<int>? payload,
    bool damageIndex = false,
    bool rename = false,
    bool badHash = false,
  }) {
    final client = GitHubUpdates(
      request: (uri, limit) async {
        requests.add(uri);
        final bytes = switch (uri.pathSegments.last) {
          'releases' => utf8.encode(
            jsonEncode([
              {'tag_name': 'v0.2.0', 'draft': true},
              {'tag_name': 'v0.1.0-alpha.4+ambiguous', 'draft': false},
              {
                'tag_name': 'v0.1.0-alpha.3',
                'draft': false,
                'prerelease': true,
                'target_commitish': revision,
                'assets': [
                  {
                    'name': updateIndex,
                    'state': 'uploaded',
                    'size': manifest.length,
                    'digest': 'sha256:${sha256.convert(manifest)}',
                  },
                  {
                    'name': rename ? 'bad' : file,
                    'state': 'uploaded',
                    'size': data.length,
                    'digest': badHash ? 'sha256:${'0' * 64}' : 'sha256:$digest',
                  },
                ],
              },
              {'tag_name': 'v0.1.0-alpha.2', 'draft': false},
            ]),
          ),
          updateIndex => damageIndex ? manifest.reversed.toList() : manifest,
          file => payload ?? data,
          _ => throw StateError('Unexpected request $uri'),
        };
        return Stream.fromIterable([bytes.sublist(0, 1), bytes.sublist(1)]);
      },
    );
    addTearDown(client.close);
    return client;
  }

  late Directory dir;
  setUp(() async {
    requests.clear();
    dir = await Directory.systemTemp.createTemp('shizuku_download_');
  });
  tearDown(() async {
    await dir.delete(recursive: true);
  });

  test('only fetch metadata until the requested download, verify the completed file', () async {
    final client = service();
    final update = (await client.check(current))!;
    expect(requests.map((url) => url.host), ['api.github.com', 'github.com']);
    expect(
      requests.last.path,
      '/$updateRepository/releases/download/v0.1.0-alpha.3/$updateIndex',
    );
    final progress = <double>[];
    final result = await client.download(update, dir, progress.add);
    expect(requests.last.pathSegments.last, file);
    expect(await result.readAsBytes(), data);
    expect(progress.last, 1);
    expect(await dir.list().length, 1);
    await result.writeAsBytes(data.reversed.toList());
    expect(await verifyUpdateFile(result, update.asset), isFalse);
  });
  test(
    'a damaged index or inconsistent GitHub asset prevents download',
    () async {
      for (final client in [
        service(damageIndex: true),
        service(badHash: true),
        service(rename: true),
      ]) {
        await expectLater(
          client.check(current),
          throwsA(isA<UpdateIntegrity>()),
        );
      }
      expect(await dir.list().isEmpty, isTrue);
    },
  );
  test(
    'partial, overlong and substituted payloads leave no installable file',
    () async {
      for (final bytes in [
        data.sublist(1),
        [...data, 255],
        data.reversed.toList(),
      ]) {
        final client = service(payload: bytes);
        final update = (await client.check(current))!;
        await expectLater(
          client.download(update, dir, (_) {}),
          throwsA(isA<UpdateIntegrity>()),
        );
        expect(await dir.list().isEmpty, isTrue);
      }
    },
  );
  test('cancelling mid-stream removes partial data', () async {
    final client = service();
    final update = (await client.check(current))!;
    await expectLater(
      client.download(update, dir, (_) => client.close()),
      throwsA(isA<HttpException>()),
    );
    expect(await dir.list().isEmpty, isTrue);
  });
}
