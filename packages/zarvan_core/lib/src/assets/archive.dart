import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart' show ZLibDecoder, ZLibEncoder;
import 'package:crypto/crypto.dart';

/// Indexed ZARVAN asset container. Payload offsets are 16-byte aligned.
class ZarvanAssetArchive {
  ZarvanAssetArchive._(this._bytes, this.entries);

  static const int formatVersion = 1;
  static const int alignment = 16;
  static const List<int> _magic = [
    0x5a,
    0x41,
    0x52,
    0x56,
    0x41,
    0x4e,
    0x41,
    0x53,
  ]; // ZARVANAS

  final Uint8List _bytes;
  final Map<String, ZarvanAssetEntry> entries;

  /// Number of packed bytes retained by this open archive.
  int get byteLength => _bytes.length;

  /// Encodes files in stable path order with per-entry zlib compression when
  /// it reduces size. The output is reproducible for identical inputs.
  static Uint8List encode(Map<String, List<int>> files) {
    final names = files.keys.toList()..sort();
    final encoded = <String, _EncodedEntry>{};
    for (final name in names) {
      _validateName(name);
      final source = Uint8List.fromList(files[name]!);
      final zipped = ZLibEncoder().encodeBytes(source);
      final useZlib = zipped.length < source.length;
      final payload = useZlib ? zipped : source;
      encoded[name] = _EncodedEntry(
        payload,
        useZlib ? 'zlib' : 'none',
        source.length,
        sha256.convert(source).toString(),
      );
    }

    var indexText = '';
    Map<String, Object?> index = {};
    for (var attempt = 0; attempt < 16; attempt++) {
      final headerLength =
          _magic.length + 4 + 8 + utf8.encode(indexText).length;
      var offset = _align(headerLength, alignment);
      final entries = <String, Object?>{};
      for (final name in names) {
        final item = encoded[name]!;
        entries[name] = {
          'offset': offset,
          'size': item.payload.length,
          'uncompressedSize': item.uncompressedSize,
          'compression': item.compression,
          'sha256': item.sha256,
        };
        offset = _align(offset + item.payload.length, alignment);
      }
      index = {'version': formatVersion, 'entries': entries};
      final next = jsonEncode(index);
      if (next == indexText) break;
      indexText = next;
      if (attempt == 15) throw StateError('Could not stabilize archive index.');
    }

    // Recompute offsets against the final index bytes, then verify the
    // self-referential index length has stabilized.
    final indexBytes = Uint8List.fromList(utf8.encode(indexText));
    final output = BytesBuilder(copy: false);
    output.add(_magic);
    final fixed = ByteData(12)
      ..setUint32(0, formatVersion, Endian.little)
      ..setUint64(4, indexBytes.length, Endian.little);
    output.add(fixed.buffer.asUint8List());
    output.add(indexBytes);
    final prefix = output.length;
    output.add(List<int>.filled(_align(prefix, alignment) - prefix, 0));
    for (final name in names) {
      final metadata = (index['entries'] as Map<String, Object?>)[name]! as Map;
      final expected = metadata['offset']! as int;
      if (output.length != expected)
        throw StateError('Archive offset drift for $name.');
      output.add(encoded[name]!.payload);
      final pad = _align(output.length, alignment) - output.length;
      output.add(List<int>.filled(pad, 0));
    }
    return output.takeBytes();
  }

  /// Opens and validates the header/index without decompressing entry data.
  static ZarvanAssetArchive open(List<int> bytes) {
    final data = Uint8List.fromList(bytes);
    if (data.length < 20 ||
        List.generate(
          _magic.length,
          (i) => data[i] == _magic[i],
        ).contains(false)) {
      throw const FormatException('Invalid .zarvanasset magic header.');
    }
    final view = ByteData.sublistView(data);
    final version = view.getUint32(8, Endian.little);
    if (version != formatVersion) {
      throw FormatException('Unsupported .zarvanasset version: $version.');
    }
    // `ByteData.getUint64` is unsupported by dart2js. The archive is already
    // held in a Uint8List, whose practical size is below 4 GiB on web, so a
    // non-zero high word cannot describe a valid in-memory web archive.
    final indexLengthLow = view.getUint32(12, Endian.little);
    final indexLengthHigh = view.getUint32(16, Endian.little);
    if (indexLengthHigh != 0) {
      throw const FormatException('Archive index is too large to load.');
    }
    final indexLength = indexLengthLow;
    if (indexLength > data.length - 20)
      throw const FormatException('Truncated archive index.');
    final indexStart = 20;
    final decoded = jsonDecode(
      utf8.decode(data.sublist(indexStart, indexStart + indexLength)),
    );
    if (decoded is! Map ||
        decoded['version'] != formatVersion ||
        decoded['entries'] is! Map) {
      throw const FormatException('Invalid .zarvanasset index.');
    }
    final entries = <String, ZarvanAssetEntry>{};
    for (final item in (decoded['entries'] as Map).entries) {
      if (item.key is! String || item.value is! Map)
        throw const FormatException('Invalid archive entry.');
      final name = item.key as String;
      _validateName(name);
      final value = item.value as Map;
      final offset = value['offset'];
      final size = value['size'];
      final rawSize = value['uncompressedSize'];
      final compression = value['compression'];
      final hash = value['sha256'];
      if (offset is! int ||
          size is! int ||
          rawSize is! int ||
          offset < _align(indexStart + indexLength, alignment) ||
          size < 0 ||
          rawSize < 0 ||
          offset + size > data.length ||
          offset % alignment != 0 ||
          !const ['none', 'zlib'].contains(compression) ||
          hash is! String ||
          !RegExp(r'^[a-f0-9]{64}$').hasMatch(hash) ||
          (compression == 'none' && size != rawSize)) {
        throw FormatException('Invalid metadata for asset "$name".');
      }
      entries[name] = ZarvanAssetEntry(
        name,
        offset,
        size,
        rawSize,
        compression as String,
        hash,
      );
    }
    final ranges = entries.values.toList()
      ..sort((left, right) => left.offset.compareTo(right.offset));
    var previousEnd = _align(indexStart + indexLength, alignment);
    for (final entry in ranges) {
      if (entry.offset < previousEnd) {
        throw FormatException('Overlapping payload range for "${entry.name}".');
      }
      previousEnd = entry.offset + entry.size;
    }
    return ZarvanAssetArchive._(data, Map.unmodifiable(entries));
  }

  /// Reads and verifies one selected asset. Other entries stay compressed.
  Uint8List read(String name) {
    final entry = entries[name];
    if (entry == null)
      throw StateError('Asset "$name" is not in this archive.');
    return decodeEntry(entry, storedBytes(name));
  }

  /// Returns the selected compressed payload for a platform worker.
  Uint8List storedBytes(String name) {
    final entry = entries[name];
    if (entry == null)
      throw StateError('Asset "$name" is not in this archive.');
    return Uint8List.fromList(
      _bytes.sublist(entry.offset, entry.offset + entry.size),
    );
  }

  /// Decompresses and verifies one stored payload using its index metadata.
  static Uint8List decodeEntry(ZarvanAssetEntry entry, List<int> stored) {
    if (stored.length != entry.size) {
      throw FormatException('Stored size mismatch for asset "${entry.name}".');
    }
    final result = Uint8List.fromList(
      entry.compression == 'zlib'
          ? ZLibDecoder().decodeBytes(
              stored,
              verify: true,
              maxOutputSize: entry.uncompressedSize,
            )
          : stored,
    );
    if (result.length != entry.uncompressedSize ||
        sha256.convert(result).toString() != entry.sha256) {
      throw FormatException(
        'Integrity check failed for asset "${entry.name}".',
      );
    }
    return result;
  }
}

/// Metadata entry describing a single file stored inside a `.zarvanasset` archive.
class ZarvanAssetEntry {
  const ZarvanAssetEntry(
    this.name,
    this.offset,
    this.size,
    this.uncompressedSize,
    this.compression,
    this.sha256,
  );
  final String name;
  final int offset;
  final int size;
  final int uncompressedSize;
  final String compression;
  final String sha256;
}

class _EncodedEntry {
  const _EncodedEntry(
    this.payload,
    this.compression,
    this.uncompressedSize,
    this.sha256,
  );
  final Uint8List payload;
  final String compression;
  final int uncompressedSize;
  final String sha256;
}

int _align(int value, int alignment) =>
    (value + alignment - 1) ~/ alignment * alignment;

void _validateName(String name) {
  if (name.isEmpty ||
      name.startsWith('/') ||
      name.split('/').contains('..') ||
      name.contains('\\')) {
    throw FormatException('Invalid archive asset path "$name".');
  }
}
