import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;
import 'package:zarvan_core/zarvan_core_ops.dart';

import 'ops_cli.dart' show findProjectRoot;

/// Local secret-management commands; database CRUD verbs come from the
/// shared operation registry and are attached to this command group.
class DatabaseCommand extends Command<int> {
  DatabaseCommand({StringSink? out, StringSink? err}) {
    addSubcommand(
      _DatabaseKeygenCommand(out: out ?? stdout, err: err ?? stderr),
    );
  }

  @override
  final name = 'db';

  @override
  final description = 'Manage the encrypted game database and its project key.';
}

class _DatabaseKeygenCommand extends Command<int> {
  _DatabaseKeygenCommand({required this.out, required this.err});

  final StringSink out;
  final StringSink err;

  @override
  final name = 'keygen';

  @override
  final description = 'Generate a unique AES-256 key for this game in .env.';

  @override
  Future<int> run() async {
    final rootPath = findProjectRoot(globalResults?['project'] as String?);
    if (rootPath == null) {
      err.writeln('No game project found. Pass --project <game-folder>.');
      return 66;
    }
    final project = ProjectRoot(rootPath);
    _ensureEnvIgnored(project);
    if (readDatabaseKey(project, allowEnvironmentFallback: false) != null) {
      final existingEnv = File(project.resolve('.env'));
      if (existingEnv.existsSync() && !Platform.isWindows) {
        Process.runSync('chmod', ['600', existingEnv.path]);
      }
      out.writeln('A Zarvan database key is already configured for this game.');
      return 0;
    }

    final bytes = List<int>.generate(32, (_) => Random.secure().nextInt(256));
    final encoded = base64Url.encode(bytes).replaceAll('=', '');
    final envPath = project.resolve('.env');
    final envFile = File(envPath);
    final prior = envFile.existsSync() ? envFile.readAsStringSync() : '';
    final kept = prior
        .split('\n')
        .where(
          (line) =>
              !RegExp(r'^\s*(?:export\s+)?ZARVAN_DB_KEY\s*=').hasMatch(line),
        )
        .join('\n')
        .trimRight();
    final content = '${kept.isEmpty ? '' : '$kept\n'}ZARVAN_DB_KEY=$encoded\n';
    final temporary = File(
      '$envPath.tmp-${pid}-${DateTime.now().microsecondsSinceEpoch}',
    );
    temporary.createSync(exclusive: true);
    if (!Platform.isWindows) {
      final chmod = Process.runSync('chmod', ['600', temporary.path]);
      if (chmod.exitCode != 0) {
        temporary.deleteSync();
        err.writeln('Could not create an owner-only .env file.');
        return 74;
      }
    }
    temporary.writeAsStringSync(content, flush: true);
    temporary.renameSync(envPath);

    out.writeln('Generated a unique 256-bit database key for this game.');
    out.writeln(
      'Stored in ${p.relative(envPath, from: project.root)} (owner-only permissions).',
    );
    out.writeln(
      'CLI and MCP will read it from this project on the next operation.',
    );
    return 0;
  }

  void _ensureEnvIgnored(ProjectRoot project) {
    final gitignore = File(project.resolve('.gitignore'));
    final current = gitignore.existsSync() ? gitignore.readAsStringSync() : '';
    if (RegExp(r'^\.env\s*$', multiLine: true).hasMatch(current)) return;
    final updated =
        '${current.trimRight()}${current.trim().isEmpty ? '' : '\n'}\n# Zarvan database key\n.env\n';
    gitignore.writeAsStringSync(updated, flush: true);
  }
}
