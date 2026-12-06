import 'dart:convert';

/// Content-addressed remote catalog generated from local asset packs.
class ZarvanRemoteAssetManifest {
  ZarvanRemoteAssetManifest({
    required Map<String, ZarvanRemotePackDescriptor> packs,
    required Map<String, String> assets,
    this.version = 1,
    this.formatVersion = 1,
  }) : packs = Map.unmodifiable(packs),
       assets = Map.unmodifiable(assets) {
    _validate();
  }

  final int version;
  final int formatVersion;
  final Map<String, ZarvanRemotePackDescriptor> packs;
  final Map<String, String> assets;

  factory ZarvanRemoteAssetManifest.fromJson(String source) {
    final decoded = jsonDecode(source);
    if (decoded is! Map ||
        decoded['version'] != 1 ||
        decoded['formatVersion'] is! int ||
        decoded['packs'] is! Map ||
        decoded['assets'] is! Map) {
      throw const FormatException('Invalid remote ZARVAN asset manifest.');
    }
    final packs = <String, ZarvanRemotePackDescriptor>{};
    for (final entry in (decoded['packs'] as Map).entries) {
      if (entry.key is! String || entry.value is! Map) {
        throw const FormatException('Invalid remote pack mapping.');
      }
      packs[entry.key as String] = ZarvanRemotePackDescriptor.fromMap(
        (entry.value as Map).cast<String, Object?>(),
      );
    }
    final assets = <String, String>{};
    for (final entry in (decoded['assets'] as Map).entries) {
      if (entry.key is! String || entry.value is! String) {
        throw const FormatException('Invalid remote asset mapping.');
      }
      assets[entry.key as String] = entry.value as String;
    }
    return ZarvanRemoteAssetManifest(
      version: decoded['version'] as int,
      formatVersion: decoded['formatVersion'] as int,
      packs: packs,
      assets: assets,
    );
  }

  String toJson() => const JsonEncoder.withIndent('  ').convert({
    'version': version,
    'formatVersion': formatVersion,
    'packs': {
      for (final id in packs.keys.toList()..sort()) id: packs[id]!.toJson(),
    },
    'assets': {
      for (final path in assets.keys.toList()..sort()) path: assets[path],
    },
  });

  void _validate() {
    if (version != 1 || formatVersion != 1) {
      throw FormatException(
        'Unsupported remote manifest version $version/$formatVersion.',
      );
    }
    if (!packs.containsKey('shared')) {
      throw const FormatException(
        'Remote manifest must include the shared pack.',
      );
    }
    for (final entry in packs.entries) {
      if (entry.key != 'shared' &&
          !RegExp(r'^scene:[A-Za-z0-9][A-Za-z0-9._-]*$').hasMatch(entry.key)) {
        throw FormatException('Invalid remote pack ID "${entry.key}".');
      }
    }
    for (final entry in assets.entries) {
      if (entry.key.isEmpty || !packs.containsKey(entry.value)) {
        throw FormatException('Invalid owner for remote asset "${entry.key}".');
      }
    }
  }
}

/// A remote pack split into integrity-checked byte ranges.
class ZarvanRemotePackDescriptor {
  ZarvanRemotePackDescriptor({
    required this.url,
    required this.size,
    required this.sha256,
    required List<ZarvanRemotePackChunk> chunks,
  }) : chunks = List.unmodifiable(chunks) {
    _validate();
  }

  final String url;
  final int size;
  final String sha256;
  final List<ZarvanRemotePackChunk> chunks;

  factory ZarvanRemotePackDescriptor.fromMap(Map<String, Object?> map) {
    if (map['url'] is! String ||
        map['size'] is! int ||
        map['sha256'] is! String ||
        map['chunks'] is! List) {
      throw const FormatException('Invalid remote pack descriptor.');
    }
    return ZarvanRemotePackDescriptor(
      url: map['url'] as String,
      size: map['size'] as int,
      sha256: map['sha256'] as String,
      chunks: [
        for (final raw in map['chunks'] as List)
          if (raw is Map)
            ZarvanRemotePackChunk.fromMap(raw.cast<String, Object?>())
          else
            throw const FormatException('Invalid remote chunk descriptor.'),
      ],
    );
  }

  Map<String, Object?> toJson() => {
    'url': url,
    'size': size,
    'sha256': sha256,
    'chunks': chunks.map((chunk) => chunk.toJson()).toList(),
  };

  void _validate() {
    if (url.trim().isEmpty ||
        size <= 0 ||
        !_isSha256(sha256) ||
        chunks.isEmpty) {
      throw const FormatException(
        'Invalid remote pack size, URL, hash, or chunk list.',
      );
    }
    var expectedOffset = 0;
    for (final chunk in chunks) {
      if (chunk.offset != expectedOffset) {
        throw const FormatException(
          'Remote pack chunks must be contiguous and ordered.',
        );
      }
      expectedOffset += chunk.length;
    }
    if (expectedOffset != size) {
      throw const FormatException(
        'Remote chunks do not cover the declared pack size.',
      );
    }
  }
}

/// One independently verifiable range in a remote pack.
class ZarvanRemotePackChunk {
  const ZarvanRemotePackChunk({
    required this.offset,
    required this.length,
    required this.sha256,
  });

  final int offset;
  final int length;
  final String sha256;

  factory ZarvanRemotePackChunk.fromMap(Map<String, Object?> map) {
    final offset = map['offset'];
    final length = map['length'];
    final hash = map['sha256'];
    if (offset is! int ||
        length is! int ||
        hash is! String ||
        offset < 0 ||
        length <= 0 ||
        !_isSha256(hash)) {
      throw const FormatException('Invalid remote chunk range or hash.');
    }
    return ZarvanRemotePackChunk(offset: offset, length: length, sha256: hash);
  }

  Map<String, Object?> toJson() => {
    'offset': offset,
    'length': length,
    'sha256': sha256,
  };
}

bool _isSha256(String value) => RegExp(r'^[a-f0-9]{64}$').hasMatch(value);
