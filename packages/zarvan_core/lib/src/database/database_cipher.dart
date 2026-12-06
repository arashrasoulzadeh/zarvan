import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// Encrypts a serialized database before it reaches persistent storage.
abstract interface class DatabaseCipher {
  /// Returns an authenticated encrypted representation of [plaintext].
  Future<String> encrypt(String plaintext);

  /// Authenticates and decrypts [ciphertext], or throws on tampering/wrong key.
  Future<String> decrypt(String ciphertext);
}

/// AES-256-GCM at-rest encryption using a key supplied by the game.
///
/// Keep the key in the platform's secure key store. Never place it beside the
/// database snapshot or in source control.
class AesGcmDatabaseCipher implements DatabaseCipher {
  /// Creates the cipher with a caller-managed 256-bit [key].
  AesGcmDatabaseCipher(this.key);

  /// The secret key provided by an OS key store or a test fixture.
  final SecretKey key;

  /// Creates a cipher from the base64url encoding of exactly 32 key bytes.
  factory AesGcmDatabaseCipher.fromBase64Url(String encodedKey) {
    final bytes = base64Url.decode(base64Url.normalize(encodedKey));
    if (bytes.length != 32) {
      throw const FormatException('AES-256 database keys must be 32 bytes.');
    }
    return AesGcmDatabaseCipher(SecretKeyData(bytes));
  }

  final AesGcm _algorithm = AesGcm.with256bits();
  static const _prefix = 'zarvan-db-aesgcm-v1:';

  @override
  Future<String> encrypt(String plaintext) async {
    final box = await _algorithm.encrypt(
      utf8.encode(plaintext),
      secretKey: key,
    );
    final bytes = <int>[...box.nonce, ...box.mac.bytes, ...box.cipherText];
    return '$_prefix${base64UrlEncode(bytes)}';
  }

  @override
  Future<String> decrypt(String ciphertext) async {
    if (!ciphertext.startsWith(_prefix)) {
      throw const FormatException('Database snapshot is not AES-GCM v1 data.');
    }
    final bytes = base64Url.decode(ciphertext.substring(_prefix.length));
    const nonceLength = 12;
    const macLength = 16;
    if (bytes.length < nonceLength + macLength) {
      throw const FormatException('Database snapshot is truncated.');
    }
    final nonce = bytes.sublist(0, nonceLength);
    final mac = bytes.sublist(nonceLength, nonceLength + macLength);
    final body = bytes.sublist(nonceLength + macLength);
    final clear = await _algorithm.decrypt(
      SecretBox(body, nonce: nonce, mac: Mac(Uint8List.fromList(mac))),
      secretKey: key,
    );
    return utf8.decode(clear);
  }
}
