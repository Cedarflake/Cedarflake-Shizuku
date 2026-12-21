import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:pub_semver/pub_semver.dart';

import '../application/app_updates.dart';
import '../domain/windows_release.dart';

typedef UpdateRequest = Future<Stream<List<int>>> Function(Uri url, int limit);

/// Only GitHub release assets are used. A manifest cannot choose the origin,
/// installer arguments or a path on disk.
class GitHubUpdates {
  GitHubUpdates({this.request});

  final UpdateRequest? request;
  HttpClient? _client;
  bool _closed = false;

  void close() {
    _closed = true;
    _client?.close(force: true);
  }

  Future<Stream<List<int>>> _get(Uri url, int limit) async {
    final client = _client ??= HttpClient()
      ..connectionTimeout = const Duration(seconds: 12)
      ..userAgent = 'Cedarflake-Shizuku';
    for (var hop = 0; hop < 4; hop++) {
      if (url.scheme != 'https' ||
          url.port != 443 ||
          url.userInfo.isNotEmpty ||
          !const {
            'api.github.com',
            'github.com',
            'release-assets.githubusercontent.com',
            'objects.githubusercontent.com',
            'github-releases.githubusercontent.com',
          }.contains(url.host)) {
        throw const FormatException('Unexpected release origin');
      }
      final req = await client.getUrl(url).timeout(const Duration(seconds: 15));
      req.followRedirects = false;
      final response = await req.close().timeout(const Duration(seconds: 20));
      if (response.isRedirect) {
        final location = response.headers.value(HttpHeaders.locationHeader);
        await response.listen(null).cancel();
        if (location == null) throw const HttpException('Missing redirect');
        url = url.resolve(location);
        continue;
      }
      if (response.statusCode != 200 || response.contentLength > limit) {
        await response.listen(null).cancel();
        throw const HttpException('Release unavailable');
      }
      return response;
    }
    throw const HttpException('Too many redirects');
  }

  Stream<List<int>> _bytes(Uri url, int limit) async* {
    if (_closed) throw const HttpException('Cancelled');
    final stream = await (request ?? _get)(url, limit);
    var total = 0;
    await for (final chunk in stream.timeout(const Duration(seconds: 30))) {
      if (_closed) throw const HttpException('Cancelled');
      total += chunk.length;
      if (total > limit) throw UpdateIntegrity();
      yield chunk;
    }
  }

  Future<Uint8List> _read(Uri url, int limit) async {
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in _bytes(url, limit)) {
      bytes.add(chunk);
    }
    return bytes.takeBytes();
  }

  Uri _asset(Version version, String file) => Uri.https(
    'github.com',
    '/$updateRepository/releases/download/v$version/$file',
  );

  Future<WindowsUpdate?> check(WindowsBuild current) async {
    if (!current.direct) return null;
    final uri = Uri.https(
      'api.github.com',
      '/repos/$updateRepository/releases',
      {'per_page': '30'},
    );
    final list =
        jsonDecode(utf8.decode(await _read(uri, 2 * 1024 * 1024))) as List;
    Version newest = current.version;
    Map<String, dynamic>? selected;
    for (final row in list.whereType<Map<String, dynamic>>()) {
      final tag = row['tag_name'];
      if (row['draft'] != false || tag is! String || !tag.startsWith('v')) {
        continue;
      }
      final version = releaseVersion(tag.substring(1));
      if (version == null ||
          version <= newest ||
          (!current.version.isPreRelease &&
              (version.isPreRelease || row['prerelease'] != false))) {
        continue;
      }
      newest = version;
      selected = row;
    }
    if (selected == null) return null;
    UpdateAsset published(String name) {
      final assets = selected!['assets'];
      if (assets is! List) throw UpdateIntegrity();
      final matches = assets.whereType<Map<String, dynamic>>().where(
        (asset) => asset['name'] == name && asset['state'] == 'uploaded',
      );
      if (matches.length != 1) throw UpdateIntegrity();
      final row = matches.single;
      final digest = row['digest'];
      if (digest is! String || !digest.startsWith('sha256:')) {
        throw UpdateIntegrity();
      }
      return UpdateAsset.parse({
        'file_name': name,
        'size': row['size'],
        'sha256': digest.substring(7),
      }, name);
    }

    final manifest = published(updateIndex);
    if (manifest.size > 32768) throw UpdateIntegrity();
    final bytes = await _read(_asset(newest, updateIndex), manifest.size);
    if (bytes.length != manifest.size ||
        sha256.convert(bytes).toString() != manifest.digest) {
      throw UpdateIntegrity();
    }
    final update = WindowsUpdate.parse(
      current,
      jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>,
      newest,
      selected['target_commitish'] as String,
    );
    final remote = published(update.asset.name);
    if (remote.size != update.asset.size ||
        remote.digest != update.asset.digest) {
      throw UpdateIntegrity();
    }
    return update;
  }

  Future<File> download(
    WindowsUpdate update,
    Directory folder,
    void Function(double) progress,
  ) async {
    final asset = update.asset;
    final package = File.fromUri(folder.uri.resolve(asset.name));
    final partial = File('${package.path}.partial');
    await partial.create(exclusive: true);
    try {
      final sink = await partial.open(mode: FileMode.writeOnly);
      var received = 0;
      var last = -1;
      try {
        await for (final bytes in _bytes(
          _asset(update.target.version, asset.name),
          asset.size,
        )) {
          await sink.writeFrom(bytes);
          received += bytes.length;
          final percent = received * 100 ~/ asset.size;
          if (percent != last) {
            last = percent;
            progress(received / asset.size);
          }
        }
        await sink.flush();
      } finally {
        await sink.close();
      }
      if (received != asset.size || !await verifyUpdateFile(partial, asset)) {
        throw UpdateIntegrity();
      }
      return await partial.rename(package.path);
    } finally {
      if (await partial.exists()) await partial.delete();
    }
  }
}

Future<bool> verifyUpdateFile(File file, UpdateAsset expected) async =>
    await FileSystemEntity.type(file.path, followLinks: false) ==
        FileSystemEntityType.file &&
    await file.length() == expected.size &&
    (await sha256.bind(file.openRead()).first).toString() == expected.digest;
