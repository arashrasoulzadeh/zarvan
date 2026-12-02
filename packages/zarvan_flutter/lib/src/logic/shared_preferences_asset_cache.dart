import 'dart:convert';
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:zarvan_assets/zarvan_assets_runtime.dart';

/// Persistent cross-platform chunk cache backed by SharedPreferences.
/// Prefer the directory-backed cache for larger native asset libraries.
class SharedPreferencesZarvanAssetPackCache implements ZarvanAssetPackCache {
  SharedPreferencesZarvanAssetPackCache(this.preferences);

  static Future<SharedPreferencesZarvanAssetPackCache> create() async =>
      SharedPreferencesZarvanAssetPackCache(
        await SharedPreferences.getInstance(),
      );

  final SharedPreferences preferences;

  String _key(String hash) {
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(hash)) {
      throw FormatException('Invalid asset cache key "$hash".');
    }
    return 'zarvan.assetpack.chunk.$hash';
  }

  @override
  Future<Uint8List?> read(String contentSha256) async {
    final key = _key(contentSha256);
    final encoded = preferences.getString(key);
    if (encoded == null) return null;
    try {
      return Uint8List.fromList(base64Decode(encoded));
    } on FormatException {
      await preferences.remove(key);
      return null;
    }
  }

  @override
  Future<void> write(String contentSha256, List<int> bytes) async {
    final saved = await preferences.setString(
      _key(contentSha256),
      base64Encode(bytes),
    );
    if (!saved) throw StateError('Could not persist remote asset chunk.');
  }

  @override
  Future<void> remove(String contentSha256) async {
    await preferences.remove(_key(contentSha256));
  }
}
