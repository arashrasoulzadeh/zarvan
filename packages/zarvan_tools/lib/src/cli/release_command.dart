import 'dart:convert';
import 'dart:io';

import 'build_ops_command.dart';

import 'package:args/command_runner.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:path/path.dart' as p;
import 'package:zarvan_core/zarvan_core.dart';

/// Environment variable holding the base64 32-byte Ed25519 signing seed, so CI
/// can sign without writing the secret to disk.
const releaseSigningKeyEnv = 'ZARVAN_RELEASE_SIGNING_KEY';

/// `zarvan release ...`: publisher-side tools for Studio's signed update feed.
///
/// Studio's update client (`Bootstrapper`) fetches `<manifestUrl>` and
/// `<manifestUrl>.sig`, verifies the Ed25519 signature against the configured
/// public key, and downloads only items whose SHA-256 matches. These commands
/// produce exactly that static layout, so any static host (GitHub Releases,
/// object storage, a plain web server) can serve as the release server.
class ReleaseCommand extends Command<int> {
  @override
  final name = 'release';
  @override
  final description =
      'Create signing keys, stage a signed Studio update feed, and verify it.';

  ReleaseCommand({Map<String, String>? environment}) {
    final env = environment ?? Platform.environment;
    addSubcommand(ReleaseKeygenCommand());
    addSubcommand(ReleaseStageCommand(environment: env));
    addSubcommand(ReleaseVerifyCommand());
    BuildReleaseEnvironmentCommands.register(this);
  }
}

/// `zarvan release keygen`: writes a new Ed25519 signing seed and its public key.
class ReleaseKeygenCommand extends Command<int> {
  @override
  final name = 'keygen';
  @override
  final description =
      'Generate an Ed25519 signing key (private seed + public key, base64).';

  ReleaseKeygenCommand() {
    argParser
      ..addOption(
        'out',
        defaultsTo: '.',
        help: 'Directory for zarvan_release.key and zarvan_release.pub.',
      )
      ..addFlag(
        'force',
        negatable: false,
        help: 'Overwrite an existing key pair.',
      );
  }

  @override
  Future<int> run() async {
    final args = argResults!;
    final dir = Directory(args['out'] as String)..createSync(recursive: true);
    final keyFile = File(p.join(dir.path, 'zarvan_release.key'));
    final pubFile = File(p.join(dir.path, 'zarvan_release.pub'));
    if (!(args['force'] as bool) &&
        (keyFile.existsSync() || pubFile.existsSync())) {
      stderr.writeln(
        'Error: ${keyFile.path} or ${pubFile.path} already exists; '
        'pass --force to replace it (existing Studio installs will reject '
        'manifests signed with a new key).',
      );
      return 1;
    }
    final pair = await ReleaseManifestSigner.generateKeyPair();
    final seed = base64Encode(await ReleaseManifestSigner.seedBytes(pair));
    final public = base64Encode(
      await ReleaseManifestSigner.publicKeyBytes(pair),
    );
    keyFile.writeAsStringSync('$seed\n');
    if (!Platform.isWindows) {
      await Process.run('chmod', ['600', keyFile.path]);
    }
    pubFile.writeAsStringSync('$public\n');
    stdout
      ..writeln('Private signing key: ${keyFile.path} (keep secret)')
      ..writeln('Public key:          ${pubFile.path}')
      ..writeln()
      ..writeln('Studio updates.publicKey: $public');
    return 0;
  }
}

/// `zarvan release stage`: copies release files into a folder with a signed
/// `manifest.json` + `manifest.json.sig`, ready to upload as-is.
class ReleaseStageCommand extends Command<int> {
  @override
  final name = 'stage';
  @override
  final description =
      'Copy release files into an output folder with a signed manifest.json.';

  @override
  String get invocation =>
      'zarvan release stage --studio-version <v> --base-url <url> '
      '--out <dir> [--item "<name>=<path>"] [file ...]';

  final Map<String, String> _environment;

  ReleaseStageCommand({Map<String, String>? environment})
    : _environment = environment ?? Platform.environment {
    argParser
      ..addOption(
        'studio-version',
        mandatory: true,
        help: 'Studio version the manifest describes, e.g. 0.2.0.',
      )
      ..addOption(
        'base-url',
        mandatory: true,
        help:
            'URL the staged files will be served from; each item URL is '
            '<base-url>/<file name>.',
      )
      ..addOption('out', mandatory: true, help: 'Output folder.')
      ..addOption(
        'key-file',
        help:
            'File holding the base64 signing seed. Defaults to the '
            '$releaseSigningKeyEnv environment variable.',
      )
      ..addOption(
        'manifest-name',
        defaultsTo: 'manifest.json',
        help: 'File name of the manifest in the output folder.',
      )
      ..addMultiOption(
        'item',
        splitCommas: false,
        help: 'A file with a display name: "<name>=<path>". Repeatable.',
      );
  }

  @override
  Future<int> run() async {
    final args = argResults!;
    final entries = <(String, File)>[];
    for (final spec in args['item'] as List<String>) {
      final eq = spec.indexOf('=');
      if (eq <= 0 || eq == spec.length - 1) {
        usageException('--item must be "<name>=<path>", got "$spec".');
      }
      entries.add((spec.substring(0, eq), File(spec.substring(eq + 1))));
    }
    for (final path in args.rest) {
      entries.add((p.basename(path), File(path)));
    }
    if (entries.isEmpty) {
      usageException('Give at least one file to publish.');
    }

    final seed = _readSeed(args['key-file'] as String?);
    if (seed == null) return 1;

    final baseUrl = args['base-url'] as String;
    final base = Uri.tryParse(baseUrl.endsWith('/') ? baseUrl : '$baseUrl/');
    if (base == null || !base.hasScheme) {
      stderr.writeln('Error: --base-url must be an absolute URL.');
      return 1;
    }

    final out = Directory(args['out'] as String)..createSync(recursive: true);
    final manifestName = args['manifest-name'] as String;
    final names = <String>{};
    final fileNames = <String>{manifestName, '$manifestName.sig'};
    final items = <ManifestItem>[];
    for (final (name, file) in entries) {
      if (!file.existsSync()) {
        stderr.writeln('Error: ${file.path} does not exist.');
        return 1;
      }
      final fileName = p.basename(file.path);
      if (!names.add(name)) {
        stderr.writeln('Error: duplicate item name "$name".');
        return 1;
      }
      if (!fileNames.add(fileName)) {
        stderr.writeln(
          'Error: "$fileName" collides with another staged file name.',
        );
        return 1;
      }
      final bytes = file.readAsBytesSync();
      final target = File(p.join(out.path, fileName));
      if (p.canonicalize(target.path) != p.canonicalize(file.path)) {
        file.copySync(target.path);
      }
      items.add(
        ManifestItem(
          name: name,
          url: base.resolve(Uri.encodeComponent(fileName)).toString(),
          size: bytes.length,
          sha256: crypto.sha256.convert(bytes).toString(),
        ),
      );
    }

    final manifest = ReleaseManifest(
      studioVersion: args['studio-version'] as String,
      items: items,
    );
    final pair = await ReleaseManifestSigner.keyPairFromSeed(seed);
    final signature = await ReleaseManifestSigner.sign(manifest, pair);
    final manifestFile = File(p.join(out.path, manifestName));
    _writeAtomic(
      manifestFile,
      '${const JsonEncoder.withIndent('  ').convert(manifest.toJson())}\n',
    );
    _writeAtomic(File('${manifestFile.path}.sig'), base64Encode(signature));
    final public = base64Encode(
      await ReleaseManifestSigner.publicKeyBytes(pair),
    );
    stdout
      ..writeln(
        'Staged ${items.length} item(s) for Studio ${manifest.studioVersion} '
        'in ${out.path}',
      )
      ..writeln('Manifest URL: ${base.resolve(manifestName)}')
      ..writeln('Public key:   $public');
    return 0;
  }

  List<int>? _readSeed(String? keyFile) {
    final String? encoded;
    if (keyFile != null) {
      final file = File(keyFile);
      if (!file.existsSync()) {
        stderr.writeln('Error: key file $keyFile does not exist.');
        return null;
      }
      encoded = file.readAsStringSync();
    } else {
      encoded = _environment[releaseSigningKeyEnv];
    }
    if (encoded == null || encoded.trim().isEmpty) {
      stderr.writeln(
        'Error: no signing key; pass --key-file or set $releaseSigningKeyEnv.',
      );
      return null;
    }
    try {
      final seed = base64Decode(encoded.trim());
      if (seed.length == 32) return seed;
    } on FormatException {
      // Reported below.
    }
    stderr.writeln('Error: the signing key must be base64 for 32 bytes.');
    return null;
  }
}

/// `zarvan release verify`: checks a manifest the way Studio will.
class ReleaseVerifyCommand extends Command<int> {
  @override
  final name = 'verify';
  @override
  final description =
      'Verify a manifest signature and, optionally, staged file checksums.';

  @override
  String get invocation =>
      'zarvan release verify (--public-key <b64> | --public-key-file <f>) '
      '[--files-dir <dir>] <manifest.json>';

  ReleaseVerifyCommand() {
    argParser
      ..addOption('public-key', help: 'Base64 32-byte Ed25519 public key.')
      ..addOption('public-key-file', help: 'File holding the public key.')
      ..addOption(
        'files-dir',
        help: 'Also check every item against the file of the same name here.',
      );
  }

  @override
  Future<int> run() async {
    final args = argResults!;
    if (args.rest.length != 1) {
      usageException('Give exactly one manifest path.');
    }
    final manifestFile = File(args.rest.single);
    final sigFile = File('${manifestFile.path}.sig');
    String? keyText = args['public-key'] as String?;
    final keyFile = args['public-key-file'] as String?;
    if (keyText == null && keyFile != null) {
      if (!File(keyFile).existsSync()) {
        stderr.writeln('Error: $keyFile does not exist.');
        return 1;
      }
      keyText = File(keyFile).readAsStringSync();
    }
    if (keyText == null) {
      usageException('Pass --public-key or --public-key-file.');
    }
    final List<int> key;
    try {
      key = base64Decode(keyText.trim());
    } on FormatException {
      stderr.writeln('Error: the public key is not valid base64.');
      return 1;
    }
    if (key.length != 32) {
      stderr.writeln('Error: the public key must be 32 bytes.');
      return 1;
    }
    if (!manifestFile.existsSync()) {
      stderr.writeln('Error: ${manifestFile.path} does not exist.');
      return 1;
    }
    final ReleaseManifest manifest;
    try {
      manifest = ReleaseManifest.fromJson(
        (jsonDecode(manifestFile.readAsStringSync()) as Map)
            .cast<String, dynamic>(),
      );
    } on Object catch (e) {
      stderr.writeln('Error: ${manifestFile.path} is not a manifest ($e).');
      return 1;
    }
    List<int>? signature;
    if (sigFile.existsSync()) {
      try {
        signature = base64Decode(sigFile.readAsStringSync().trim());
      } on FormatException {
        signature = const [0];
      }
    }
    final check = await ReleaseManifestVerifier.fromPublicKeyBytes(
      key,
    ).verify(manifest, signature);
    if (!check.ok) {
      stderr.writeln(
        'Error: manifest rejected (${check.rejection!.name}); Studio will not '
        'offer any item from it.',
      );
      return 1;
    }
    stdout.writeln(
      'Signature OK: Studio ${manifest.studioVersion}, '
      '${manifest.items.length} item(s).',
    );

    final filesDir = args['files-dir'] as String?;
    if (filesDir == null) return 0;
    var failures = 0;
    for (final item in manifest.items) {
      final fileName = Uri.decodeComponent(
        Uri.parse(
          item.url,
        ).pathSegments.lastWhere((s) => s.isNotEmpty, orElse: () => ''),
      );
      final file = File(p.join(filesDir, fileName));
      if (!file.existsSync()) {
        stderr.writeln('${item.name}: missing $fileName');
        failures++;
        continue;
      }
      final bytes = file.readAsBytesSync();
      final checksum = ReleaseManifestVerifier.verifyChecksum(item, bytes);
      if (!checksum.ok || bytes.length != item.size) {
        stderr.writeln('${item.name}: $fileName does not match the manifest');
        failures++;
      } else {
        stdout.writeln('${item.name}: OK');
      }
    }
    return failures == 0 ? 0 : 1;
  }
}

void _writeAtomic(File target, String contents) {
  final temp = File('${target.path}.tmp')..writeAsStringSync(contents);
  temp.renameSync(target.path);
}
