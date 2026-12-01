import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../context.dart';
import '../level_check.dart';
import '../operation.dart';
import '../param.dart';
import '../paths.dart';
import '../project/git_status.dart';
import '../project/project_manifest.dart';
import '../project/project_search.dart';
import '../project/project_tree.dart';
import '../project/studio_project.dart';
import '../result.dart';

StudioProject _project(OpContext ctx) => StudioProject.open(ctx.project!.root);

const _maxEditableFileBytes = 1024 * 1024;
const _maxEditableBinaryBytes = 16 * 1024 * 1024;

String _editablePath(OpContext ctx, String raw) {
  final path = raw.replaceAll('\\', '/');
  final normalized = p.posix.normalize(path);
  if (normalized != path || normalized == '.' || normalized.endsWith('/')) {
    throw OpError(
      ErrorCode.invalidParams,
      'Use a normalized project-relative file path.',
    );
  }
  if (_isProtectedProjectPath(path)) {
    throw OpError(
      ErrorCode.forbidden,
      'This path contains repository metadata, API credentials, or signing secrets and cannot be edited by file operations.',
    );
  }
  final absolute = ctx.project!.resolve(path);
  var probe = ctx.project!.root;
  for (final part in p.posix.split(path)) {
    probe = p.join(probe, part);
    if (FileSystemEntity.isLinkSync(probe)) {
      throw OpError(
        ErrorCode.forbidden,
        'Files reached through symbolic links cannot be edited.',
      );
    }
    if (!Directory(probe).existsSync() && !File(probe).existsSync()) break;
  }
  if (Directory(absolute).existsSync()) {
    throw OpError(ErrorCode.invalidParams, 'The path must name a file.');
  }
  return path;
}

String? _readEditableText(OpContext ctx, String path) {
  final absolute = ctx.project!.resolve(path);
  try {
    final text = ctx.files.read(absolute);
    if (text != null &&
        (utf8.encode(text).length > _maxEditableFileBytes ||
            text.contains('\u0000') ||
            text.contains('\uFFFD'))) {
      throw OpError(
        ErrorCode.tooLarge,
        'The file is larger than 1 MiB or is not valid UTF-8 text.',
      );
    }
    return text;
  } on OpError {
    rethrow;
  } on Object {
    throw OpError(
      ErrorCode.forbidden,
      '$path is not a readable UTF-8 text file.',
    );
  }
}

String? _pubspecField(String text, String key) => RegExp(
  '^$key:\\s*(.+)\$',
  multiLine: true,
).firstMatch(text)?.group(1)?.trim().replaceAll(RegExp('[\'"]'), '');

bool _isProtectedProjectPath(String path) {
  final parts = p.posix.split(path.replaceAll('\\', '/'));
  final name = parts.isEmpty ? '' : parts.last.toLowerCase();
  return parts.contains('.git') ||
      parts.contains('.studio') ||
      name == '.env' ||
      (name.startsWith('.env.') && name != '.env.example') ||
      name == 'key.properties' ||
      name.endsWith('.jks') ||
      name.endsWith('.keystore');
}

Map<String, Object?> _info(ProjectRoot root) {
  final pubspec = File(p.join(root.root, 'pubspec.yaml')).readAsStringSync();
  final project = StudioProject.open(root.root);
  final engine = RegExp(
    r'^\s{2}((?:zarvan|engine)_\w+):\s*$[\s\S]*?ref:\s*(\S+)',
    multiLine: true,
  );
  final refs = <String, String>{};
  for (final m in engine.allMatches(pubspec)) {
    refs[m.group(1)!] = m.group(2)!;
  }
  int count(String dir, String ext) {
    final d = Directory(p.join(root.root, dir));
    return d.existsSync()
        ? d
              .listSync(recursive: true)
              .whereType<File>()
              .where((f) => f.path.endsWith(ext))
              .length
        : 0;
  }

  return {
    'name': _pubspecField(pubspec, 'name'),
    'root': root.root,
    'version': _pubspecField(pubspec, 'version'),
    'engine': refs,
    'flutterProject': pubspec.contains('flutter:'),
    'counts': {
      'levels': project.levelPaths().length,
      'graphs': project.graphPaths().length,
      'prefabs': count('prefabs', '.json'),
      'codeFiles': project.codeFiles().length,
    },
  };
}

/// `project.*`: opening a project and looking at it.
List<Operation> projectOperations() => [
  Operation(
    name: 'project.create',
    summary:
        'Generate a new game project from a starter template (needs the Flutter SDK).',
    description:
        'Runs `zarvan create` because it runs `flutter create` and `pub get`. The API server delegates to the installed '
        '`zarvan` CLI; call with `apply:true` to execute, otherwise it returns a command preview. Process writes are not journalled for undo.',
    kind: OperationKind.write,
    scope: OperationScope.pure,
    requiresFlutter: true,
    params: const [
      Param(
        'name',
        ParamType.string,
        required: true,
        positional: true,
        description: 'Name of the generated Flutter project.',
      ),
      Param(
        'template',
        ParamType.enumeration,
        options: ['default_game', 'topdown_game', 'strategy_game', 'idle_game'],
        defaultValue: 'default_game',
        description: 'Starter project to scaffold.',
      ),
      Param(
        'org',
        ParamType.string,
        defaultValue: 'com.example',
        description: 'Reverse-domain identifier for application bundles.',
      ),
      Param(
        'outputDir',
        ParamType.string,
        defaultValue: '.',
        description: 'Directory in which to create the generated project.',
      ),
      Param(
        'ref',
        ParamType.string,
        defaultValue: 'main',
        description:
            'Engine Git ref to pin; internal dependency refs must agree.',
      ),
    ],
    handler: (ctx, a) => throw OpError(
      ErrorCode.unsupported,
      'project.create needs the Flutter SDK; run zarvan create.',
    ),
  ),
  Operation(
    name: 'project.upgrade',
    summary:
        'Upgrade a project to the current engine version (needs the Flutter SDK).',
    description:
        'Runs `zarvan upgrade` because it runs `flutter pub upgrade`. The API server delegates to the installed '
        '`zarvan` CLI; call with `apply:true` to execute, otherwise it returns a command preview. Process writes are not journalled for undo.',
    kind: OperationKind.write,
    scope: OperationScope.project,
    requiresFlutter: true,
    params: const [
      Param(
        'ref',
        ParamType.string,
        defaultValue: 'main',
        description: 'Git ref (branch or tag) to upgrade engine packages to.',
      ),
    ],
    handler: (ctx, a) => throw OpError(
      ErrorCode.unsupported,
      'project.upgrade needs the Flutter SDK; run zarvan upgrade.',
    ),
  ),
  Operation(
    name: 'project.open',
    summary:
        'Open a game project folder; every project operation then works inside it.',
    description:
        'Sets the one open project of this session. The folder must contain `pubspec.yaml` and game assets '
        '(`assets/levels`, `assets/idle_game.json`, and/or `assets/game_config.json`). '
        'This is the only operation that takes an absolute path. Servers started with a fixed `--project` refuse it.',
    kind: OperationKind.read,
    scope: OperationScope.pure,
    params: const [
      Param(
        'path',
        ParamType.string,
        required: true,
        positional: true,
        description: 'Absolute or working-directory-relative project folder.',
      ),
    ],
    errors: {
      ErrorCode.notFound:
          'The folder, its pubspec.yaml, or recognisable game assets are missing.',
      ErrorCode.forbidden: 'This server is fixed to one project.',
    },
    handler: (ctx, a) {
      if (!ctx.allowProjectSwitch && ctx.project != null ||
          !ctx.allowProjectOpen) {
        throw OpError(
          ErrorCode.forbidden,
          'This server cannot open or switch projects.',
        );
      }
      if (ctx.allowOpen.isNotEmpty) {
        final abs = ProjectRoot(a['path']! as String).root;
        final allowed = ctx.allowOpen.any(
          (g) => RegExp(
            '^${g.split('*').map(RegExp.escape).join('.*')}\$',
          ).hasMatch(abs),
        );
        if (!allowed) {
          throw OpError(
            ErrorCode.forbidden,
            'This server may not open $abs.',
            hint: 'Allowed: ${ctx.allowOpen.join(', ')}',
          );
        }
      }
      try {
        StudioProject.open(a['path']! as String);
      } on ProjectOpenException catch (e) {
        throw OpError(ErrorCode.notFound, e.message);
      }
      ctx.project = ProjectRoot(a['path']! as String);
      return OpOutcome.data(_info(ctx.project!));
    },
  ),
  Operation(
    name: 'project.close',
    summary: 'Close the open project.',
    description:
        'Forgets the open project; project operations fail until another is opened.',
    kind: OperationKind.read,
    scope: OperationScope.project,
    idempotent: true,
    errors: {ErrorCode.forbidden: 'This server is fixed to one project.'},
    handler: (ctx, a) {
      if (!ctx.allowProjectSwitch) {
        throw OpError(
          ErrorCode.forbidden,
          'This server is fixed to its project and cannot close it.',
        );
      }
      ctx.project = null;
      return const OpOutcome.data({'closed': true});
    },
  ),
  Operation(
    name: 'project.info',
    summary: 'Name, version, engine refs and counts of the open project.',
    description:
        'Read from `pubspec.yaml` and the project folders. Counts levels, graphs, prefabs and Dart files.',
    kind: OperationKind.read,
    scope: OperationScope.project,
    idempotent: true,
    handler: (ctx, a) => OpOutcome.data(_info(ctx.project!)),
  ),
  Operation(
    name: 'project.manifest',
    summary: 'Write or update `project.json` (name, engine version, levels).',
    description:
        'Merges into any existing `project.json`, keeping unknown keys (notes). '
        '`name` and `engineVersion` come from `pubspec.yaml`; `levels` lists every '
        'JSON under `assets/levels`. Undoable. Same payload as `zarvan studio project-manifest`.',
    kind: OperationKind.write,
    scope: OperationScope.project,
    params: const [],
    handler: (ctx, a) {
      final rel = 'project.json';
      final abs = ctx.project!.resolve(rel);
      final before = ctx.files.read(abs);
      final manifest = projectManifestFor(ctx);
      final after = encodeProjectManifest(manifest);
      return OpOutcome.proposal(
        Proposal([FileChange(path: rel, before: before, after: after)]),
        data: {
          'path': rel,
          'name': manifest['name'],
          'engineVersion': manifest['engineVersion'],
          'levels': manifest['levels'],
          'created': before == null,
        },
      );
    },
  ),
  Operation(
    name: 'project.tree',
    summary:
        'List the project files (generated and hidden folders left out), optionally by kind.',
    description:
        'The same tree the studio shows. `filter` keeps one kind of file: code, level, graph, image, data or other.',
    kind: OperationKind.read,
    scope: OperationScope.project,
    idempotent: true,
    params: const [
      Param(
        'filter',
        ParamType.enumeration,
        options: ['all', 'code', 'level', 'graph', 'image', 'data', 'other'],
        defaultValue: 'all',
        description: 'File category to include in the project tree.',
      ),
      Param(
        'limit',
        ParamType.integer,
        min: 1,
        max: 20000,
        defaultValue: 2000,
        description: 'Maximum number of matching results returned.',
      ),
    ],
    handler: (ctx, a) {
      final all = listProjectTree(ctx.project!.root);
      final kind = FileKind.values.firstWhere((k) => k.name == a['filter']);
      final shown = kind == FileKind.all ? all : filterFiles(all, kind);
      final limit = a['limit']! as int;
      return OpOutcome.data(
        {
          'entries': [
            for (final e in shown.take(limit))
              {
                'path': e.relativePath,
                'isDirectory': e.isDirectory,
                'kind': kindOf(e).name,
                'depth': e.depth,
              },
          ],
          'truncated': shown.length > limit,
          'total': shown.length,
        },
        warnings: [
          if (shown.length > limit) 'showing $limit of ${shown.length} entries',
        ],
      );
    },
    examples: const [
      Example('Only levels', {'filter': 'level'}),
    ],
  ),
  Operation(
    name: 'project.search',
    summary: 'Find text in the project\'s code, level, graph and data files.',
    description:
        'Case-insensitive substring search, as the studio\'s Find in project. Returns file, line and the line text.',
    kind: OperationKind.read,
    scope: OperationScope.project,
    idempotent: true,
    params: const [
      Param(
        'query',
        ParamType.string,
        required: true,
        positional: true,
        description: 'Case-insensitive text substring to find.',
      ),
      Param(
        'limit',
        ParamType.integer,
        min: 1,
        max: 2000,
        defaultValue: 200,
        description: 'Maximum number of matching results returned.',
      ),
    ],
    handler: (ctx, a) {
      final root = ctx.project!.root;
      final found = searchProject(
        root,
        listProjectTree(root),
        a['query']! as String,
      );
      final limit = a['limit']! as int;
      return OpOutcome.data({
        'matches': [
          for (final m in found.take(limit))
            {
              'path': m.relativePath,
              'line': m.line,
              'column': m.character,
              'text': m.lineText,
            },
        ],
        'truncated': found.length > limit,
      });
    },
  ),
  Operation(
    name: 'project.validate',
    summary: 'Check every level in the project against the component schemas.',
    description:
        'Loads each file under `assets/levels` (not the play-test snapshot) and reports schema errors and warnings '
        'per file, like `zarvan studio validate`. `strict` also counts warnings as failures in `ok`.',
    kind: OperationKind.read,
    scope: OperationScope.project,
    idempotent: true,
    params: const [
      Param(
        'strict',
        ParamType.boolean,
        defaultValue: false,
        description: 'Treat warnings as failures.',
      ),
    ],
    handler: (ctx, a) {
      final project = _project(ctx);
      var errors = 0, warnings = 0;
      final levels = <Map<String, Object?>>[];
      for (final rel in project.levelPaths()) {
        final text = ctx.files.read(ctx.project!.resolve(rel));
        final check = text == null
            ? const LevelCheck(fatal: 'unreadable')
            : checkLevelText(text);
        errors += check.errors.length + (check.fatal == null ? 0 : 1);
        warnings += check.warnings.length;
        levels.add({'path': rel, ...check.toJson()});
      }
      return OpOutcome.data({
        'ok': errors == 0 && !(a['strict'] == true && warnings > 0),
        'levels': levels,
        'errors': errors,
        'warnings': warnings,
      });
    },
  ),
  Operation(
    name: 'project.write_file',
    summary: 'Create or replace a UTF-8 text file in the open project.',
    description:
        'Use this for game code and configuration that do not have a dedicated structured operation. '
        'The file is limited to 1 MiB. Changes always show a diff and require the returned confirmation token. '
        'Level JSON still passes the normal level validator. API credentials, signing keys, repository metadata '
        'and binary files are not writable through this operation.',
    kind: OperationKind.destructive,
    scope: OperationScope.project,
    params: const [
      Param(
        'path',
        ParamType.path,
        required: true,
        positional: true,
        description: 'Project-relative UTF-8 text file to create or replace.',
      ),
      Param(
        'content',
        ParamType.string,
        required: true,
        description: 'Complete new file contents, up to 1 MiB of UTF-8 text.',
      ),
    ],
    errors: {
      ErrorCode.forbidden: 'Protected path, symbolic link, or non-text file.',
      ErrorCode.tooLarge: 'Input or existing file exceeds 1 MiB.',
      ErrorCode.confirmationRequired:
          'Review the diff and repeat with its confirmation token.',
    },
    handler: (ctx, a) {
      final path = _editablePath(ctx, a['path']! as String);
      final content = a['content']! as String;
      if (utf8.encode(content).length > _maxEditableFileBytes ||
          content.contains('\u0000')) {
        throw OpError(
          ErrorCode.tooLarge,
          'Content must be UTF-8 text up to 1 MiB.',
        );
      }
      final before = _readEditableText(ctx, path);
      return OpOutcome.proposal(
        Proposal([
          FileChange(path: path, before: before, after: content),
        ], summary: before == null ? 'Create $path' : 'Replace $path'),
        data: {
          'path': path,
          'created': before == null,
          'bytes': utf8.encode(content).length,
        },
      );
    },
    examples: const [
      Example('Create a project config', {
        'path': 'assets/game_settings.json',
        'content': '{"musicVolume":0.7}',
      }),
    ],
  ),
  Operation(
    name: 'project.write_binary',
    summary: 'Create or replace a binary asset in the open project.',
    description:
        'Writes a base64-encoded asset such as an image, audio clip, or font. The decoded file is limited to 16 MiB. '
        'Changes show a hash and byte-size diff and require the returned confirmation token. '
        'API credentials, signing keys, repository metadata, and symbolic-link targets are excluded.',
    kind: OperationKind.destructive,
    scope: OperationScope.project,
    params: const [
      Param(
        'path',
        ParamType.path,
        required: true,
        positional: true,
        description: 'Project-relative binary asset path.',
      ),
      Param(
        'contentBase64',
        ParamType.string,
        required: true,
        secret: true,
        description:
            'Complete new asset contents, base64 encoded, up to 16 MiB decoded.',
      ),
    ],
    errors: {
      ErrorCode.forbidden: 'Protected path or symbolic link.',
      ErrorCode.invalidParams: 'contentBase64 is not valid base64.',
      ErrorCode.tooLarge: 'Input or existing file exceeds 16 MiB.',
      ErrorCode.confirmationRequired:
          'Review the diff and repeat with its confirmation token.',
    },
    handler: (ctx, a) {
      final path = _editablePath(ctx, a['path']! as String);
      final encoded = a['contentBase64']! as String;
      if (encoded.length > ((_maxEditableBinaryBytes + 2) ~/ 3) * 4) {
        throw OpError(ErrorCode.tooLarge, 'Binary content exceeds 16 MiB.');
      }
      final Uint8List content;
      try {
        content = Uint8List.fromList(base64.decode(encoded));
      } on FormatException {
        throw OpError(
          ErrorCode.invalidParams,
          'contentBase64 must be valid base64.',
        );
      }
      if (content.length > _maxEditableBinaryBytes) {
        throw OpError(ErrorCode.tooLarge, 'Binary content exceeds 16 MiB.');
      }
      final absolute = ctx.project!.resolve(path);
      final before = ctx.files.readBytes(absolute);
      if (before != null && before.length > _maxEditableBinaryBytes) {
        throw OpError(
          ErrorCode.tooLarge,
          'Existing binary file exceeds 16 MiB.',
        );
      }
      return OpOutcome.proposal(
        Proposal(
          [FileChange(path: path, beforeBytes: before, afterBytes: content)],
          summary: before == null
              ? 'Create binary asset $path'
              : 'Replace binary asset $path',
        ),
        data: {
          'path': path,
          'created': before == null,
          'bytes': content.length,
        },
      );
    },
    examples: const [
      Example('Create an image asset', {
        'path': 'assets/images/icon.png',
        'contentBase64': 'iVBORw0KGgo=',
      }),
    ],
  ),
  Operation(
    name: 'project.patch_file',
    summary: 'Replace an exact text snippet in one project file.',
    description:
        'Reads a UTF-8 text file and replaces the requested number of exact matches. '
        'The proposed change is diffed, validated, and requires a confirmation token before writing. '
        'Use project.read_file first so the match is based on current content.',
    kind: OperationKind.destructive,
    scope: OperationScope.project,
    params: const [
      Param(
        'path',
        ParamType.path,
        required: true,
        positional: true,
        description: 'Project-relative UTF-8 text file to patch.',
      ),
      Param(
        'find',
        ParamType.string,
        required: true,
        description: 'Exact non-empty text to find.',
      ),
      Param(
        'replace',
        ParamType.string,
        required: true,
        description: 'Text to insert in place of each match; may be empty.',
      ),
      Param(
        'occurrences',
        ParamType.integer,
        min: 1,
        max: 10000,
        defaultValue: 1,
        description:
            'Expected exact match count; mismatches fail without writing.',
      ),
    ],
    errors: {
      ErrorCode.notFound: 'The file does not exist.',
      ErrorCode.validationFailed:
          'The exact match count differs from occurrences.',
      ErrorCode.forbidden: 'Protected path, symbolic link, or non-text file.',
      ErrorCode.tooLarge: 'File exceeds 1 MiB.',
      ErrorCode.confirmationRequired:
          'Review the diff and repeat with its confirmation token.',
    },
    handler: (ctx, a) {
      final path = _editablePath(ctx, a['path']! as String);
      final before = _readEditableText(ctx, path);
      if (before == null)
        throw OpError(ErrorCode.notFound, 'No file at $path.');
      final find = a['find']! as String;
      if (find.isEmpty) {
        throw OpError(ErrorCode.invalidParams, 'find must not be empty.');
      }
      final matches = RegExp(RegExp.escape(find)).allMatches(before).length;
      final expected = a['occurrences']! as int;
      if (matches != expected) {
        throw OpError(
          ErrorCode.validationFailed,
          'Expected $expected exact match(es) in $path, found $matches.',
          details: {'expected': expected, 'found': matches},
        );
      }
      final after = before.replaceAll(find, a['replace']! as String);
      if (utf8.encode(after).length > _maxEditableFileBytes ||
          after.contains('\u0000')) {
        throw OpError(
          ErrorCode.tooLarge,
          'Patched file would exceed the 1 MiB text limit.',
        );
      }
      return OpOutcome.proposal(
        Proposal(
          [FileChange(path: path, before: before, after: after)],
          summary:
              'Patch $path ($matches replacement${matches == 1 ? '' : 's'})',
        ),
        data: {'path': path, 'replacements': matches},
      );
    },
    examples: const [
      Example('Update a constant', {
        'path': 'lib/main.dart',
        'find': 'const title = \'Game\';',
        'replace': 'const title = \'My Game\';',
      }),
    ],
  ),
  Operation(
    name: 'project.delete_file',
    summary: 'Delete one text or binary file from the open project.',
    description:
        'Individual UTF-8 text files up to 1 MiB and binary assets up to 16 MiB can be removed. '
        'The operation previews the diff and requires a confirmation token. Use project.tree and '
        'project.read_file to inspect text targets first.',
    kind: OperationKind.destructive,
    scope: OperationScope.project,
    params: const [
      Param(
        'path',
        ParamType.path,
        required: true,
        positional: true,
        description: 'Project-relative UTF-8 text file to remove.',
      ),
    ],
    errors: {
      ErrorCode.notFound: 'The file does not exist.',
      ErrorCode.forbidden: 'Protected path or symbolic link.',
      ErrorCode.tooLarge: 'File exceeds 16 MiB.',
      ErrorCode.confirmationRequired:
          'Review the diff and repeat with its confirmation token.',
    },
    handler: (ctx, a) {
      final path = _editablePath(ctx, a['path']! as String);
      final bytes = ctx.files.readBytes(ctx.project!.resolve(path));
      if (bytes == null) throw OpError(ErrorCode.notFound, 'No file at $path.');
      if (bytes.length > _maxEditableBinaryBytes) {
        throw OpError(ErrorCode.tooLarge, 'File exceeds 16 MiB.');
      }
      String? text;
      if (bytes.length <= _maxEditableFileBytes) {
        try {
          final decoded = utf8.decode(bytes);
          if (!decoded.contains('\u0000')) text = decoded;
        } on FormatException {
          // Keep the original bytes so binary assets can be removed as-is.
        }
      }
      return OpOutcome.proposal(
        Proposal([
          FileChange(
            path: path,
            before: text,
            beforeBytes: text == null ? bytes : null,
          ),
        ], summary: 'Delete $path'),
        data: {'path': path, 'deleted': true},
      );
    },
  ),
  Operation(
    name: 'project.read_file',
    summary: 'Read one text file of the project.',
    description:
        'Any UTF-8 text file inside the project, up to 1 MiB. Binary files, credentials, signing files, repository '
        'metadata and the complete `.studio/` directory are refused.',
    kind: OperationKind.read,
    scope: OperationScope.project,
    idempotent: true,
    params: const [
      Param(
        'path',
        ParamType.path,
        required: true,
        positional: true,
        description: 'Project-relative UTF-8 text file to read.',
      ),
    ],
    errors: {
      ErrorCode.notFound: 'No such file.',
      ErrorCode.tooLarge: 'Over 1 MiB.',
      ErrorCode.forbidden: 'The file is withheld or not text.',
    },
    handler: (ctx, a) {
      final rel = (a['path']! as String).replaceAll('\\', '/');
      final abs = ctx.project!.resolve(rel);
      if (_isProtectedProjectPath(rel)) {
        throw OpError(
          ErrorCode.forbidden,
          'Credential, signing, repository metadata, and .studio files are never served.',
        );
      }
      final String? text;
      try {
        text = ctx.files.read(abs);
      } on Exception {
        throw OpError(
          ErrorCode.forbidden,
          '$rel is not readable as UTF-8 text.',
        );
      }
      if (text == null) throw OpError(ErrorCode.notFound, 'No file at $rel.');
      if (text.length > 1024 * 1024) {
        throw OpError(ErrorCode.tooLarge, '$rel is larger than 1 MiB.');
      }
      if (text.contains('\u0000') || text.contains('\uFFFD')) {
        throw OpError(ErrorCode.forbidden, '$rel is not a UTF-8 text file.');
      }
      return OpOutcome.data({'path': rel, 'text': text, 'bytes': text.length});
    },
  ),
  Operation(
    name: 'project.git_status',
    summary:
        'Which files git sees as changed (empty when the project is not in a git repository).',
    description:
        'M modified, A added, D deleted, R renamed, ? untracked, ! conflicted. Paths are relative to the project.',
    kind: OperationKind.read,
    scope: OperationScope.project,
    idempotent: true,
    handler: (ctx, a) async {
      final changes = await readGitStatus(ctx.project!.root);
      return OpOutcome.data({
        'available':
            changes.isNotEmpty ||
            Directory(p.join(ctx.project!.root, '.git')).existsSync(),
        'changes': {for (final e in changes.entries) e.key: e.value.badge},
      });
    },
  ),
];
