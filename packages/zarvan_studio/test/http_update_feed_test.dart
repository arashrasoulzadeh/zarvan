import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_studio/src/bootstrap/bootstrapper.dart';
import 'package:zarvan_studio/src/bootstrap/update_config.dart';

/// End-to-end check of the published update layout (what `zarvan release stage` writes) served
/// over real HTTP, including the redirect GitHub Releases uses for `releases/download/...`.
void main() {
  late Directory tmp;
  late HttpServer server;
  late Map<String, List<int>> files;

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('http_update_');
    files = {};
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final path = request.uri.path;
      if (path.startsWith('/releases/download/')) {
        // GitHub answers release downloads with a 302 to its asset CDN.
        request.response
          ..statusCode = HttpStatus.found
          ..headers.set(
            HttpHeaders.locationHeader,
            '/cdn/${path.substring('/releases/download/'.length)}',
          );
      } else if (path.startsWith('/cdn/') &&
          files.containsKey(path.substring(5))) {
        request.response.add(files[path.substring(5)]!);
      } else {
        request.response.statusCode = HttpStatus.notFound;
      }
      await request.response.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
    tmp.deleteSync(recursive: true);
  });

  String url(String name) =>
      'http://${server.address.host}:${server.port}/releases/download/$name';

  Future<UpdateConfig> publish(Map<String, String> items) async {
    final pair = await ReleaseManifestSigner.generateKeyPair();
    final manifest = ReleaseManifest(
      studioVersion: '0.2.0',
      items: [
        for (final MapEntry(:key, :value) in items.entries)
          ManifestItem(
            name: key,
            url: url('studio-v0.2.0/$key.zip'),
            size: utf8.encode(value).length,
            sha256: crypto.sha256.convert(utf8.encode(value)).toString(),
          ),
      ],
    );
    for (final MapEntry(:key, :value) in items.entries) {
      files['studio-v0.2.0/$key.zip'] = utf8.encode(value);
    }
    files['studio-updates/manifest.json'] = utf8.encode(
      const JsonEncoder.withIndent('  ').convert(manifest.toJson()),
    );
    files['studio-updates/manifest.json.sig'] = utf8.encode(
      base64Encode(await ReleaseManifestSigner.sign(manifest, pair)),
    );
    return UpdateConfig(
      url('studio-updates/manifest.json'),
      await ReleaseManifestSigner.publicKeyBytes(pair),
    );
  }

  test(
    'Studio verifies and installs a published feed over HTTP redirects',
    () async {
      final config = await publish({'templates': 'T1', 'brushes': 'B1'});
      final boot = config.bootstrapper(Directory('${tmp.path}/cache'));

      final plan = await boot.check();
      expect(plan.problem, PlanProblem.none);
      expect(plan.items.map((i) => i.item.name), ['templates', 'brushes']);
      for (final item in plan.items) {
        item.decision = Decision.accept;
      }
      expect(await boot.installAccepted(plan.items), isEmpty);
      expect(boot.fileFor('templates')!.readAsStringSync(), 'T1');
      expect(boot.fileFor('brushes')!.readAsStringSync(), 'B1');
    },
  );

  test(
    'a feed with a missing signature or a corrupted file is refused',
    () async {
      final config = await publish({'templates': 'T1'});
      final boot = config.bootstrapper(Directory('${tmp.path}/cache'));

      files['studio-v0.2.0/templates.zip'] = utf8.encode('evil');
      final plan = await boot.check();
      plan.items.single.decision = Decision.accept;
      final failed = await boot.installAccepted(plan.items);
      expect(failed.single.error, contains('checksum mismatch'));
      expect(boot.fileFor('templates'), isNull);

      files.remove('studio-updates/manifest.json.sig');
      final unsigned = await boot.check();
      expect(unsigned.problem, PlanProblem.rejected);
      expect(unsigned.rejection, ManifestRejection.unsigned);
    },
  );
}
