import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import 'pipeline_cache.dart';
import 'pipeline_config.dart';

const _limit = 128 * 1024 * 1024;
final _keyPattern = RegExp(r'^[a-f0-9]{64}$');

Future<List<int>> _bounded(Stream<List<int>> stream) async {
  final bytes = <int>[];
  await for (final chunk in stream) {
    if (bytes.length + chunk.length > _limit)
      throw const FormatException('Cache payload too large.');
    bytes.addAll(chunk);
  }
  return bytes;
}

/// Local-first cache with authenticated HTTP transport for trusted CI workers.
/// Remote failures fall back to local execution. Only trusted writers may use it.
class RemotePipelineCache implements PipelineCache {
  /// Creates a cache using HTTPS or loopback HTTP and a bearer token.
  RemotePipelineCache(this.local, this.endpoint, this.token) {
    if (!_safeEndpoint(endpoint) || token.length < 32) {
      throw ArgumentError(
        'Remote cache requires HTTPS or loopback HTTP and a 32-character token.',
      );
    }
  }

  /// Verified local cache used to materialize and validate entries.
  final FilePipelineCache local;

  /// Cache service origin.
  final Uri endpoint;

  /// Authentication token.
  final String token;

  @override
  Future<String?> keyFor(
    PipelineStepConfig step,
    Map<String, Map<String, Object?>> outputs,
  ) => local.keyFor(step, outputs);

  Future<List<int>?> _request(String key, {List<int>? upload}) async {
    if (!_keyPattern.hasMatch(key)) return null;
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    try {
      final uri = endpoint.replace(path: '/entries/$key');
      final request = await client.openUrl(upload == null ? 'GET' : 'PUT', uri);
      request.followRedirects = false;
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      if (upload != null) request.add(upload);
      final response = await request.close().timeout(
        const Duration(seconds: 30),
      );
      if (response.statusCode != 200) return null;
      final data = await _bounded(
        response,
      ).timeout(const Duration(seconds: 60));
      if (upload == null &&
          response.headers.value('x-content-sha256') !=
              sha256.convert(data).toString())
        return null;
      return data;
    } on Exception {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  @override
  Future<CachedStepResult?> restore(PipelineStepConfig step, String key) async {
    final hit = await local.restore(step, key);
    if (hit != null) return hit;
    final bytes = await _request(key);
    if (bytes == null) return null;
    final root = Directory(local.directory)..createSync(recursive: true);
    final staging = root.createTempSync('.remote-');
    try {
      final archive = ZipDecoder().decodeBytes(bytes, verify: true);
      var total = 0;
      final seen = <String>{};
      for (final entry in archive) {
        final parts = entry.name.split('/');
        if (entry.isSymbolicLink ||
            entry.name.contains('\\') ||
            parts.any(
              (s) => s.isEmpty || s == '.' || s == '..' || s.contains(':'),
            ) ||
            !seen.add(entry.name) ||
            !entry.isFile)
          return null;
        total += entry.size;
        if (total > _limit) return null;
        final file = File(p.joinAll([staging.path, ...parts]));
        file.parent.createSync(recursive: true);
        await file.writeAsBytes(entry.content as List<int>);
      }
      if (!File(p.join(staging.path, 'manifest.json')).existsSync())
        return null;
      final destination = Directory(p.join(root.path, key));
      if (!destination.existsSync()) {
        try {
          await staging.rename(destination.path);
        } on FileSystemException {
          if (!destination.existsSync()) rethrow;
        }
      }
      return await local.restore(step, key);
    } on Exception {
      return null;
    } finally {
      if (staging.existsSync()) await staging.delete(recursive: true);
    }
  }

  @override
  Future<void> store(
    PipelineStepConfig step,
    String key,
    Map<String, Object?> outputs,
  ) async {
    await local.store(step, key, outputs);
    if (!_keyPattern.hasMatch(key)) return;
    final dir = Directory(p.join(local.directory, key));
    if (!dir.existsSync()) return;
    final archive = Archive();
    var total = 0;
    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is Link) return;
      if (entity is File) {
        final length = await entity.length();
        total += length;
        if (total > _limit) return;
        final name = p.split(p.relative(entity.path, from: dir.path)).join('/');
        archive.addFile(ArchiveFile(name, length, await entity.readAsBytes()));
      }
    }
    final encoded = ZipEncoder().encode(archive);
    if (encoded.length <= _limit) await _request(key, upload: encoded);
  }
}

bool _safeEndpoint(Uri uri) =>
    uri.userInfo.isEmpty &&
    !uri.hasQuery &&
    !uri.hasFragment &&
    (uri.path.isEmpty || uri.path == '/') &&
    (uri.scheme == 'https' ||
        (uri.scheme == 'http' &&
            const ['127.0.0.1', 'localhost', '::1'].contains(uri.host)));

/// Authenticated loopback cache service. Expose through a trusted TLS proxy only.
class BuildCacheServer {
  BuildCacheServer._(this._server, this.directory, this._tokenHash) {
    _server.listen((request) async {
      try {
        final auth =
            request.headers.value(HttpHeaders.authorizationHeader) ?? '';
        final hash = sha256.convert(utf8.encode(auth)).bytes;
        var diff = 0;
        for (var i = 0; i < hash.length; i++) {
          diff |= hash[i] ^ _tokenHash[i];
        }
        final segments = request.uri.pathSegments;
        if (diff != 0) {
          request.response.statusCode = 401;
        } else if (segments.length != 2 ||
            segments[0] != 'entries' ||
            !_keyPattern.hasMatch(segments[1])) {
          request.response.statusCode = 404;
        } else {
          final file = File(p.join(directory, '${segments[1]}.zip'));
          if (request.method == 'GET' && file.existsSync()) {
            final bytes = await file.readAsBytes();
            request.response.headers.set(
              'x-content-sha256',
              sha256.convert(bytes).toString(),
            );
            request.response.add(bytes);
          } else if (request.method == 'PUT') {
            final bytes = await _bounded(request);
            final temp = File(
              '${file.path}.${Random.secure().nextInt(1 << 32)}.tmp',
            );
            await temp.writeAsBytes(bytes, flush: true);
            try {
              if (!file.existsSync()) await temp.rename(file.path);
            } finally {
              if (temp.existsSync()) await temp.delete();
            }
          } else {
            request.response.statusCode = 404;
          }
        }
      } on Exception {
        request.response.statusCode = 400;
      } finally {
        await request.response.close();
      }
    });
  }

  final HttpServer _server;

  /// Storage directory for immutable cache entries.
  final String directory;
  final List<int> _tokenHash;

  /// Starts a loopback listener. The directory must be protected from other writers.
  static Future<BuildCacheServer> start({
    required String directory,
    required String token,
    int port = 7423,
  }) async {
    if (token.length < 32)
      throw ArgumentError('Cache token must have 32 characters.');
    await Directory(directory).create(recursive: true);
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
    return BuildCacheServer._(
      server,
      directory,
      sha256.convert(utf8.encode('Bearer $token')).bytes,
    );
  }

  /// Bound listener port.
  int get port => _server.port;

  /// Stops accepting requests.
  Future<void> close() => _server.close(force: true);
}

/// Enables remote caching only when the host explicitly configures an endpoint.
PipelineCache remoteCacheFromEnvironment(FilePipelineCache local) {
  final url = Platform.environment['ZARVAN_REMOTE_CACHE_URL'];
  if (url == null || url.isEmpty) return local;
  final token = Platform.environment['ZARVAN_REMOTE_CACHE_TOKEN'] ?? '';
  return RemotePipelineCache(local, Uri.parse(url), token);
}
