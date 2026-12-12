import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_tools/src/cli/release_command.dart';

Future<int> _run(
  List<String> args, {
  Map<String, String> env = const {},
}) async {
  final runner = CommandRunner<int>('zarvan', 'test')
    ..addCommand(ReleaseCommand(environment: env));
  return (await runner.run(['release', ...args])) ?? 0;
}

void main() {
  late Directory tmp;

  setUp(() => tmp = Directory.systemTemp.createTempSync('release_cmd_'));
  tearDown(() => tmp.deleteSync(recursive: true));

  Future<(String seed, String public)> keygen() async {
    final keys = p.join(tmp.path, 'keys');
    expect(await _run(['keygen', '--out', keys]), 0);
    return (
      File(p.join(keys, 'zarvan_release.key')).readAsStringSync().trim(),
      File(p.join(keys, 'zarvan_release.pub')).readAsStringSync().trim(),
    );
  }

  File input(String name, String contents) => File(p.join(tmp.path, 'in', name))
    ..createSync(recursive: true)
    ..writeAsStringSync(contents);

  test('keygen writes a 32-byte seed and matching public key', () async {
    final (seed, public) = await keygen();
    expect(base64Decode(seed), hasLength(32));
    expect(base64Decode(public), hasLength(32));
    final pair = await ReleaseManifestSigner.keyPairFromSeed(
      base64Decode(seed),
    );
    expect(
      await ReleaseManifestSigner.publicKeyBytes(pair),
      base64Decode(public),
    );
    if (!Platform.isWindows) {
      final mode = File(
        p.join(tmp.path, 'keys', 'zarvan_release.key'),
      ).statSync().mode;
      expect(mode & 0x3f, 0, reason: 'key must not be group/world readable');
    }
  });

  test('keygen refuses to overwrite an existing key without --force', () async {
    await keygen();
    expect(await _run(['keygen', '--out', p.join(tmp.path, 'keys')]), 1);
    expect(
      await _run(['keygen', '--out', p.join(tmp.path, 'keys'), '--force']),
      0,
    );
  });

  test('stage copies files and writes a manifest Studio accepts', () async {
    final (seed, public) = await keygen();
    final dmg = input('EngineStudio-0.2.0.dmg', 'mac installer');
    final templates = input('templates 0.2.0.zip', 'template bytes');
    final out = p.join(tmp.path, 'site');

    final code = await _run(
      [
        'stage',
        '--studio-version',
        '0.2.0',
        '--base-url',
        'https://example.com/releases/studio-v0.2.0',
        '--out',
        out,
        '--item',
        'Studio for macOS=${dmg.path}',
        templates.path,
      ],
      env: {releaseSigningKeyEnv: seed},
    );
    expect(code, 0);

    final manifestFile = File(p.join(out, 'manifest.json'));
    final manifest = ReleaseManifest.fromJson(
      jsonDecode(manifestFile.readAsStringSync()) as Map<String, dynamic>,
    );
    expect(manifest.studioVersion, '0.2.0');
    expect(manifest.items.map((i) => i.name), [
      'Studio for macOS',
      'templates 0.2.0.zip',
    ]);
    final first = manifest.items.first;
    expect(
      first.url,
      'https://example.com/releases/studio-v0.2.0/EngineStudio-0.2.0.dmg',
    );
    expect(first.size, 'mac installer'.length);
    expect(
      first.sha256,
      crypto.sha256.convert(utf8.encode('mac installer')).toString(),
    );
    expect(manifest.items.last.url, endsWith('/templates%200.2.0.zip'));
    expect(File(p.join(out, 'templates 0.2.0.zip')).existsSync(), isTrue);

    final signature = base64Decode(
      File('${manifestFile.path}.sig').readAsStringSync(),
    );
    final verdict = await ReleaseManifestVerifier.fromPublicKeyBytes(
      base64Decode(public),
    ).verify(manifest, signature);
    expect(verdict.ok, isTrue);

    expect(
      await _run([
        'verify',
        '--public-key',
        public,
        '--files-dir',
        out,
        manifestFile.path,
      ]),
      0,
    );
  });

  test('stage reads the key from --key-file', () async {
    await keygen();
    final out = p.join(tmp.path, 'site');
    expect(
      await _run([
        'stage',
        '--studio-version',
        '1.0.0',
        '--base-url',
        'https://example.com/r/',
        '--out',
        out,
        '--key-file',
        p.join(tmp.path, 'keys', 'zarvan_release.key'),
        input('a.zip', 'a').path,
      ]),
      0,
    );
    expect(File(p.join(out, 'manifest.json.sig')).existsSync(), isTrue);
  });

  test(
    'stage fails without a key, with a bad key, or a missing file',
    () async {
      final file = input('a.zip', 'a').path;
      final base = [
        'stage',
        '--studio-version',
        '1.0.0',
        '--base-url',
        'https://example.com/r',
        '--out',
        p.join(tmp.path, 'site'),
      ];
      expect(await _run([...base, file]), 1);
      expect(
        await _run([...base, file], env: {releaseSigningKeyEnv: 'bm9wZQ=='}),
        1,
      );
      final (seed, _) = await keygen();
      expect(
        await _run(
          [...base, p.join(tmp.path, 'missing.zip')],
          env: {releaseSigningKeyEnv: seed},
        ),
        1,
      );
    },
  );

  test('stage rejects duplicate staged file names', () async {
    final (seed, _) = await keygen();
    final a = input('a.zip', 'a');
    final b = File(p.join(tmp.path, 'other', 'a.zip'))
      ..createSync(recursive: true)
      ..writeAsStringSync('b');
    expect(
      await _run(
        [
          'stage',
          '--studio-version',
          '1.0.0',
          '--base-url',
          'https://example.com/r',
          '--out',
          p.join(tmp.path, 'site'),
          '--item',
          'A=${a.path}',
          '--item',
          'B=${b.path}',
        ],
        env: {releaseSigningKeyEnv: seed},
      ),
      1,
    );
  });

  test(
    'verify rejects a tampered manifest, a wrong key and a bad file',
    () async {
      final (seed, public) = await keygen();
      final out = p.join(tmp.path, 'site');
      await _run(
        [
          'stage',
          '--studio-version',
          '1.0.0',
          '--base-url',
          'https://example.com/r',
          '--out',
          out,
          input('a.zip', 'a').path,
        ],
        env: {releaseSigningKeyEnv: seed},
      );
      final manifestPath = p.join(out, 'manifest.json');

      File(p.join(out, 'a.zip')).writeAsStringSync('tampered');
      expect(
        await _run([
          'verify',
          '--public-key',
          public,
          '--files-dir',
          out,
          manifestPath,
        ]),
        1,
      );

      final other = await ReleaseManifestSigner.generateKeyPair();
      final otherPublic = base64Encode(
        await ReleaseManifestSigner.publicKeyBytes(other),
      );
      expect(
        await _run(['verify', '--public-key', otherPublic, manifestPath]),
        1,
      );

      final json =
          jsonDecode(File(manifestPath).readAsStringSync())
              as Map<String, dynamic>;
      json['studioVersion'] = '9.9.9';
      File(manifestPath).writeAsStringSync(jsonEncode(json));
      expect(await _run(['verify', '--public-key', public, manifestPath]), 1);

      File('$manifestPath.sig').deleteSync();
      expect(await _run(['verify', '--public-key', public, manifestPath]), 1);
    },
  );
}
