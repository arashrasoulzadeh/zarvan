import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:zarvan_core/zarvan_core_ops.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart';
import 'package:path/path.dart' as p;

export 'package:zarvan_core/zarvan_core_ops.dart'
    show AtlasCatalog, AtlasEntry, atlasCatalogFile;

/// Decoding the declared atlases needs `dart:ui`, so it stays in the studio; the catalog data itself
/// (`AtlasCatalog`) lives in `zarvan_core` where the operation registry can read it.
extension AtlasCatalogLoad on AtlasCatalog {
  /// Identifies a complete set of atlas files without decoding textures.
  /// Missing files return null so failed loads can be retried on restart.
  String? fileFingerprint(String projectRoot) {
    final ids = entries.keys.toList()..sort();
    final parts = <Object>[];
    try {
      for (final id in ids) {
        final entry = entries[id]!;
        parts.add(id);
        for (final relativePath in [entry.image, entry.manifest]) {
          final path = p.join(projectRoot, relativePath);
          final stat = File(path).statSync();
          if (stat.type != FileSystemEntityType.file) return null;
          parts.add([
            path,
            stat.modified.microsecondsSinceEpoch,
            stat.changed.microsecondsSinceEpoch,
            stat.size,
          ]);
        }
      }
      return jsonEncode(parts);
    } on FileSystemException {
      return null;
    }
  }

  /// Decodes every declared atlas from [projectRoot]. An atlas whose files cannot be
  /// read is left out, so the preview falls back to shapes for it.
  Future<Map<String, SpriteAtlas>> load(String projectRoot) async {
    final loaded = <String, SpriteAtlas>{};
    for (final entry in entries.entries) {
      ui.Codec? codec;
      ui.Image? decodedImage;
      try {
        final bytes = await File(
          p.join(projectRoot, entry.value.image),
        ).readAsBytes();
        codec = await ui.instantiateImageCodec(bytes);
        final frame = await codec.getNextFrame();
        final image = frame.image;
        decodedImage = image;
        final manifest =
            jsonDecode(
                  await File(
                    p.join(projectRoot, entry.value.manifest),
                  ).readAsString(),
                )
                as Map<String, dynamic>;
        loaded[entry.key] = SpriteAtlas.fromManifest(image, manifest);
        decodedImage = null;
      } on Object {
        decodedImage?.dispose();
        continue;
      } finally {
        codec?.dispose();
      }
    }
    return loaded;
  }
}
