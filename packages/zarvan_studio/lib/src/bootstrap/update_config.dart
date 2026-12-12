import 'dart:convert';
import 'dart:io';

import 'package:zarvan_core/zarvan_core.dart';
import 'package:path/path.dart' as p;

import 'bootstrapper.dart';

/// Where the studio checks for updates, from the `updates` object in `studio_prefs.json`:
///
/// ```json
/// { "updates": { "manifestUrl": "https://example.com/studio/manifest.json",
///                "publicKey": "<base64 of the publisher's 32-byte Ed25519 key>" } }
/// ```
///
/// Both are required: without a key nothing could be verified, so an unconfigured studio makes
/// no network requests at all.
///
/// Official release builds may also carry a default source compiled in with
/// `--dart-define=ZARVAN_UPDATE_MANIFEST_URL=<url>` and
/// `--dart-define=ZARVAN_UPDATE_PUBLIC_KEY=<base64 key>` ([builtIn]). A source in the prefs
/// file always takes precedence ([resolve]); development builds define neither and stay off.
class UpdateConfig {
  UpdateConfig(this.manifestUrl, this.publicKey);

  final String manifestUrl;
  final List<int> publicKey;

  static const _builtInManifestUrl = String.fromEnvironment(
    'ZARVAN_UPDATE_MANIFEST_URL',
  );
  static const _builtInPublicKey = String.fromEnvironment(
    'ZARVAN_UPDATE_PUBLIC_KEY',
  );

  /// The source compiled into this build, or null when the build defines none.
  static UpdateConfig? builtIn() =>
      fromValues(_builtInManifestUrl, _builtInPublicKey);

  /// The source in [prefs] when present, otherwise [fallback] (by default [builtIn]).
  static UpdateConfig? resolve(
    File prefs, {
    UpdateConfig? Function()? fallback,
  }) => load(prefs) ?? (fallback ?? builtIn)();

  /// A config for [url] and base64 [key], or null when either is missing or the key is not
  /// exactly 32 bytes.
  static UpdateConfig? fromValues(Object? url, Object? key) {
    if (url is! String || url.trim().isEmpty || key is! String) return null;
    try {
      final bytes = base64Decode(key.trim());
      return bytes.length == 32 ? UpdateConfig(url.trim(), bytes) : null;
    } on FormatException {
      return null;
    }
  }

  /// The config in [prefs], or null when it is absent or incomplete.
  static UpdateConfig? load(File prefs) {
    try {
      final json = jsonDecode(prefs.readAsStringSync());
      final updates = json is Map ? json['updates'] : null;
      if (updates is! Map) return null;
      return fromValues(updates['manifestUrl'], updates['publicKey']);
    } on Object {
      return null;
    }
  }

  /// A [Bootstrapper] for this config, caching under [cacheDir].
  Bootstrapper bootstrapper(Directory cacheDir, {ReleaseServer? server}) =>
      Bootstrapper(
        server: server ?? HttpReleaseServer(manifestUrl),
        verifier: ReleaseManifestVerifier.fromPublicKeyBytes(publicKey),
        cacheDir: cacheDir,
      );
}

/// The downloaded-packs folder, beside the studio prefs.
Directory studioCacheDir({Map<String, String>? env}) {
  final e = env ?? Platform.environment;
  final home = e['HOME'] ?? e['USERPROFILE'] ?? '.';
  return Directory(p.join(home, '.zarvan', 'cache'));
}
