import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:code_assets/code_assets.dart';
import 'package:crypto/crypto.dart';
import 'package:hooks/hooks.dart';

import 'desktop_libraries.dart';

const _maxDownloadBytes = 4 * 1024 * 1024;
const _maxLibraryBytes = 2 * 1024 * 1024;
const _maxArchiveEntries = 512;
const _maxExpandedBytes = 32 * 1024 * 1024;
const _timeout = Duration(seconds: 60);

void main(List<String> arguments) async {
  await build(arguments, (input, output) async {
    if (!input.config.buildCodeAssets) return;
    final os = input.config.code.targetOS;
    final arch = input.config.code.targetArchitecture;
    final libraries = bassLibraries(os, arch);
    final platform = os == OS.windows ? 'win' : os.name;
    final cache = Directory.fromUri(
      input.outputDirectoryShared.resolve('$platform-$arch-2041203-2040c06/'),
    );
    await cache.create(recursive: true);
    for (final library in libraries) {
      final target = File.fromUri(cache.uri.resolve(library.name));
      final digest = library.sliceSha ?? library.librarySha;
      if (!await _hasDigest(target, digest, _maxLibraryBytes)) {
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
        if (os == OS.macOS) {
          await _extractSlice(extracted, target, arch, digest);
        } else {
          if (os == OS.windows) {
            _checkWindowsX64(extracted, library.name);
          } else {
            _checkLinux(extracted, arch, library.name);
          }
          await target.writeAsBytes(extracted, flush: true);
        }
      }
      output.assets.code.add(
        CodeAsset(
          package: input.packageName,
          name: library.asset,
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
  // The pinned digest is checked before parsing. Extract only the exact library;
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
      throw StateError('Expected one bounded library at $path.');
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

void _checkLinux(Uint8List bytes, Architecture arch, String name) {
  final data = ByteData.sublistView(bytes);
  final machine = arch == Architecture.arm64 ? 183 : 62;
  if (bytes.length < 64 ||
      data.getUint32(0) != 0x7f454c46 ||
      bytes[4] != 2 ||
      bytes[5] != 1 ||
      data.getUint16(16, Endian.little) != 3 ||
      data.getUint16(18, Endian.little) != machine) {
    throw StateError('Expected a Linux $arch ELF library: $name');
  }
}

// Flutter combines one file per requested architecture and rewrites both
// install names. Supplying the upstream universal binary twice breaks lipo.
Future<void> _extractSlice(
  Uint8List bytes,
  File target,
  Architecture arch,
  String digest,
) async {
  final universal = File('${target.path}.universal');
  await universal.writeAsBytes(bytes, flush: true);
  final result = await Process.run('xcrun', [
    'lipo',
    universal.path,
    '-thin',
    arch == Architecture.arm64 ? 'arm64' : 'x86_64',
    '-output',
    target.path,
  ]);
  if (result.exitCode != 0) {
    throw StateError('Could not extract BASS $arch: ${result.stderr}');
  }
  if (!await _hasDigest(target, digest, _maxLibraryBytes)) {
    throw StateError('Invalid BASS $arch library: ${target.path}');
  }
}
