import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:code_assets/code_assets.dart';
import 'package:crypto/crypto.dart';
import 'package:hooks/hooks.dart';

const _maxDownloadBytes = 4 * 1024 * 1024;
const _maxLibraryBytes = 2 * 1024 * 1024;
const _maxArchiveEntries = 512;
const _maxExpandedBytes = 32 * 1024 * 1024;
const _timeout = Duration(seconds: 60);

const _libraries = [
  (
    archive: 'bass24.zip',
    sourcePath: '/files/bass24.zip',
    archiveSha:
        '3a03ec9a33d0f4f9d167660da51c8bb1432e8977496995455ab137277d69636e',
    entry: 'x64/bass.dll',
    name: 'bass.dll',
    librarySha:
        'febb2cf1882d554c3a958280777da0b69f07de6e262df271de11c56e4a54afd4',
  ),
  (
    archive: 'bass_fx24.zip',
    sourcePath: '/files/z/0/bass_fx24.zip',
    archiveSha:
        'a4baf602865941963127acb15ed12627d108189f99c2757970432ae7da0366cd',
    entry: 'x64/bass_fx.dll',
    name: 'bass_fx.dll',
    librarySha:
        'a6e1847eef52d882b4137af514d834c2e220daceb417c821d1e502fb7a34c84a',
  ),
];

void main(List<String> arguments) async {
  await build(arguments, (input, output) async {
    if (!input.config.buildCodeAssets) return;
    if (input.config.code.targetOS != OS.windows ||
        input.config.code.targetArchitecture != Architecture.x64) {
      throw UnsupportedError('bass_bpm supports Windows x64.');
    }
    final cache = Directory.fromUri(
      input.outputDirectoryShared.resolve('win-x64-2041203-2040c06/'),
    );
    await cache.create(recursive: true);
    for (final library in _libraries) {
      final target = File.fromUri(cache.uri.resolve(library.name));
      if (!await _hasDigest(target, library.librarySha, _maxLibraryBytes)) {
        final archiveFile = File.fromUri(cache.uri.resolve(library.archive));
        if (!await _hasDigest(
          archiveFile,
          library.archiveSha,
          _maxDownloadBytes,
        )) {
          final bytes = await _download(
            Uri.https('www.un4seen.com', library.sourcePath),
          );
          _checkDigest(bytes, library.archiveSha, library.archive);
          await archiveFile.writeAsBytes(bytes, flush: true);
        }
        final bytes = await archiveFile.readAsBytes();
        _checkDigest(bytes, library.archiveSha, library.archive);
        final extracted = _extract(bytes, library.entry);
        _checkDigest(extracted, library.librarySha, library.name);
        _checkWindowsX64(extracted, library.name);
        await target.writeAsBytes(extracted, flush: true);
      }
      output.assets.code.add(
        CodeAsset(
          package: input.packageName,
          name: library.name,
          linkMode: DynamicLoadingBundled(),
          file: target.uri,
        ),
      );
    }
  });
}

Future<bool> _hasDigest(File file, String digest, int limit) async {
  if (!await file.exists()) return false;
  final length = await file.length();
  if (length <= 0 || length > limit) return false;
  return sha256.convert(await file.readAsBytes()).toString() == digest;
}

void _checkDigest(List<int> bytes, String expected, String name) {
  if (sha256.convert(bytes).toString() != expected) {
    throw StateError(
      'SHA-256 mismatch for $name; review the upstream release.',
    );
  }
}

Future<Uint8List> _download(Uri uri) async {
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 15)
    ..autoUncompress = false;
  try {
    return await (() async {
      final request = await client.getUrl(uri);
      request.followRedirects = false;
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException(
          'Expected HTTP 200, got ${response.statusCode}.',
          uri: uri,
        );
      }
      if (response.contentLength > _maxDownloadBytes) {
        throw StateError('Download exceeds the archive size limit: $uri');
      }
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(const Duration(seconds: 15))) {
        if (bytes.length + chunk.length > _maxDownloadBytes) {
          throw StateError('Download exceeds the archive size limit: $uri');
        }
        bytes.add(chunk);
      }
      return bytes.takeBytes();
    })().timeout(_timeout);
  } finally {
    client.close(force: true);
  }
}

Uint8List _extract(Uint8List bytes, String path) {
  // The pinned digest is checked before parsing. Extract only the exact DLL;
  // archive filenames never become filesystem paths.
  final archive = ZipDecoder().decodeBytes(bytes, throwOnError: true);
  try {
    if (archive.length > _maxArchiveEntries) {
      throw StateError('Archive contains too many entries.');
    }
    var expandedSize = 0;
    for (final entry in archive) {
      if (entry.size < 0 || entry.size > _maxExpandedBytes) {
        throw StateError('Archive entry exceeds the expanded size limit.');
      }
      expandedSize += entry.size;
      if (expandedSize > _maxExpandedBytes) {
        throw StateError('Archive exceeds the expanded size limit.');
      }
    }
    final matches = archive.where((entry) => entry.name == path).toList();
    if (matches.length != 1 ||
        !matches.single.isFile ||
        matches.single.isSymbolicLink ||
        matches.single.size <= 0 ||
        matches.single.size > _maxLibraryBytes) {
      throw StateError('Expected one bounded Windows x64 library at $path.');
    }
    final content = matches.single.readBytes();
    if (content == null || content.length != matches.single.size) {
      throw StateError('Invalid library data at $path.');
    }
    return Uint8List.fromList(content);
  } finally {
    archive.clearSync();
  }
}

void _checkWindowsX64(Uint8List bytes, String name) {
  if (bytes.length < 64 || bytes[0] != 0x4d || bytes[1] != 0x5a) {
    throw StateError('Invalid PE library: $name');
  }
  final data = ByteData.sublistView(bytes);
  final pe = data.getUint32(0x3c, Endian.little);
  if (pe > bytes.length - 6 ||
      data.getUint32(pe, Endian.little) != 0x00004550 ||
      data.getUint16(pe + 4, Endian.little) != 0x8664) {
    throw StateError('Expected an AMD64 PE library: $name');
  }
}
