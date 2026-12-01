import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../bootstrap/bootstrap_screen.dart';
import '../bootstrap/update_config.dart';
import '../prefs/recent_projects.dart';
import '../prefs/shortcuts.dart' show studioPrefsFile;
import '../prefs/strings.dart';
import 'git_status.dart';
import 'create_project.dart';
import 'project_screen.dart';
import 'studio_project.dart';

/// Asks for a game project folder and opens it. Takes a typed path for now: a
/// native folder picker needs a plugin, which is added once package access is
/// available.
class ProjectOpenScreen extends StatefulWidget {
  /// Called with the project once it opens. The app passes [openProject];
  /// tests pass their own.
  final void Function(BuildContext context, StudioProject project) onOpened;

  /// Where the "Updates" window checks. Null reads `updates` from `studio_prefs.json`; tests
  /// pass their own so no real file or network is involved.
  final UpdateConfig? Function()? updateConfig;

  /// Prefs file for the recent-projects list. Null uses `~/.zarvan/studio_prefs.json`.
  final File? prefsFile;

  /// Injectable for tests; the default runs the installed `zarvan` CLI.
  final Future<CreateProjectResult> Function({
    required String name,
    required String template,
    required String outputDirectory,
  })?
  createProject;

  const ProjectOpenScreen({
    super.key,
    required this.onOpened,
    this.updateConfig,
    this.prefsFile,
    this.createProject,
  });

  /// Opens the project's level list. Shared by the app and tests that don't
  /// need to override it.
  static void openProject(BuildContext context, StudioProject project) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ProjectScreen(project: project, gitRunner: runGit),
      ),
    );
  }

  @override
  State<ProjectOpenScreen> createState() => _ProjectOpenScreenState();
}

class _ProjectOpenScreenState extends State<ProjectOpenScreen> {
  final _path = TextEditingController();
  String? _error;
  late List<String> _recent;

  File get _prefs => widget.prefsFile ?? studioPrefsFile();

  @override
  void initState() {
    super.initState();
    _recent = loadRecentProjects(_prefs);
  }

  @override
  void dispose() {
    _path.dispose();
    super.dispose();
  }

  /// Opens the system folder picker and fills the path field with the choice.
  /// Cancelling leaves the field as it was.
  Future<void> _browse() async {
    final folder = await getDirectoryPath();
    if (folder == null) return;
    setState(() {
      _path.text = folder;
      _error = null;
    });
  }

  /// Opens the updates window, or says why it cannot: with no server and key configured the
  /// studio makes no network requests at all.
  void _openUpdates() {
    final config =
        (widget.updateConfig ?? () => UpdateConfig.load(studioPrefsFile()))();
    if (config == null) {
      showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          key: const Key('updates-not-configured'),
          title: Text(
            StudioStrings.t('project_open_screen.no_update_server_configured'),
          ),
          content: const Text(
            'Add an "updates" section with "manifestUrl" and "publicKey" to '
            '~/.zarvan/studio_prefs.json. Without the publisher\'s key nothing '
            'downloaded could be verified, so the studio does not check.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BootstrapScreen(
          bootstrapper: config.bootstrapper(studioCacheDir()),
        ),
      ),
    );
  }

  void _open([String? path]) {
    final target = (path ?? _path.text).trim();
    if (path != null) _path.text = target;
    try {
      final project = StudioProject.open(target);
      rememberRecentProject(project.root, _prefs);
      setState(() {
        _recent = loadRecentProjects(_prefs);
        _error = null;
      });
      widget.onOpened(context, project);
    } on ProjectOpenException catch (e) {
      setState(() => _error = e.message);
    }
  }

  void _forget(String path) {
    forgetRecentProject(path, _prefs);
    setState(() => _recent = loadRecentProjects(_prefs));
  }

  Future<void> _showCreateProject() async {
    final createdPath = await showDialog<String>(
      context: context,
      builder: (context) => _CreateProjectDialog(
        createProject: widget.createProject ?? runCreateProject,
      ),
    );
    if (createdPath != null && mounted) _open(createdPath);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(StudioStrings.t('project_open_screen.open_project')),
        actions: [
          TextButton.icon(
            key: const Key('create-project'),
            onPressed: _showCreateProject,
            icon: const Icon(Icons.add),
            label: Text(StudioStrings.t('project_open_screen.create_project')),
          ),
          IconButton(
            key: const Key('open-updates'),
            tooltip: StudioStrings.t('bootstrap_screen.updates_and_downloads'),
            onPressed: _openUpdates,
            icon: const Icon(Icons.system_update_alt),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: SingleChildScrollView(
            key: const Key('project-entry-scroll'),
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  key: const Key('project-path'),
                  controller: _path,
                  decoration: InputDecoration(
                    labelText: StudioStrings.t(
                      'project_open_screen.game_project_folder',
                    ),
                    hintText: '/path/to/my_game',
                    border: const OutlineInputBorder(),
                  ),
                  onSubmitted: (_) => _open(),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    OutlinedButton(
                      key: const Key('browse-project'),
                      onPressed: _browse,
                      child: Text(
                        StudioStrings.t('project_open_screen.browse'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        key: const Key('open-project'),
                        onPressed: () => _open(),
                        child: Text(
                          StudioStrings.t('project_open_screen.open'),
                        ),
                      ),
                    ),
                  ],
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    key: const Key('open-error'),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
                if (_recent.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  Text(
                    StudioStrings.t('project_open_screen.recent'),
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 200),
                    child: ListView.builder(
                      key: const Key('recent-projects'),
                      shrinkWrap: true,
                      itemCount: _recent.length,
                      itemBuilder: (context, i) {
                        final path = _recent[i];
                        return ListTile(
                          key: Key('recent-$i'),
                          dense: true,
                          leading: const Icon(Icons.folder_open, size: 18),
                          title: Text(p.basename(path)),
                          subtitle: Text(
                            Directory(path).existsSync()
                                ? path
                                : '${StudioStrings.t('project_open_screen.missing_folder')} · $path',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: IconButton(
                            key: Key('remove-recent-$i'),
                            tooltip: StudioStrings.t(
                              'project_open_screen.remove_recent',
                            ),
                            onPressed: () => _forget(path),
                            icon: const Icon(Icons.close),
                          ),
                          onTap: () => _open(path),
                        );
                      },
                    ),
                  ),
                ] else ...[
                  const SizedBox(height: 24),
                  Card(
                    key: const Key('project-entry-empty'),
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            StudioStrings.t('project_open_screen.empty_title'),
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            StudioStrings.t('project_open_screen.empty_help'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CreateProjectDialog extends StatefulWidget {
  final Future<CreateProjectResult> Function({
    required String name,
    required String template,
    required String outputDirectory,
  })
  createProject;

  const _CreateProjectDialog({required this.createProject});

  @override
  State<_CreateProjectDialog> createState() => _CreateProjectDialogState();
}

class _CreateProjectDialogState extends State<_CreateProjectDialog> {
  final _name = TextEditingController();
  final _directory = TextEditingController();
  String _template = 'default_game';
  String? _error;
  bool _creating = false;

  @override
  void dispose() {
    _name.dispose();
    _directory.dispose();
    super.dispose();
  }

  Future<void> _browse() async {
    final directory = await getDirectoryPath();
    if (directory != null) setState(() => _directory.text = directory);
  }

  Future<void> _create() async {
    final name = _name.text.trim();
    final outputDirectory = _directory.text.trim();
    if (!RegExp(r'^[a-z][a-z0-9_]*$').hasMatch(name)) {
      setState(
        () => _error = StudioStrings.t('project_open_screen.invalid_name'),
      );
      return;
    }
    if (outputDirectory.isEmpty || !Directory(outputDirectory).existsSync()) {
      setState(
        () => _error = StudioStrings.t('project_open_screen.invalid_directory'),
      );
      return;
    }

    setState(() {
      _creating = true;
      _error = null;
    });
    final result = await widget.createProject(
      name: name,
      template: _template,
      outputDirectory: outputDirectory,
    );
    if (!mounted) return;
    if (result.succeeded) {
      Navigator.of(context).pop(p.join(outputDirectory, name));
      return;
    }
    setState(() {
      _creating = false;
      _error = result.output.isEmpty
          ? StudioStrings.t('project_open_screen.create_failed')
          : result.output;
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    key: const Key('create-project-dialog'),
    title: Text(StudioStrings.t('project_open_screen.create_project')),
    content: SizedBox(
      width: 480,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('new-project-name'),
            controller: _name,
            enabled: !_creating,
            decoration: InputDecoration(
              labelText: StudioStrings.t('project_open_screen.project_name'),
              hintText: 'my_game',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('new-project-directory'),
            controller: _directory,
            enabled: !_creating,
            decoration: InputDecoration(
              labelText: StudioStrings.t('project_open_screen.parent_folder'),
              suffixIcon: IconButton(
                tooltip: StudioStrings.t('project_open_screen.browse'),
                onPressed: _creating ? null : _browse,
                icon: const Icon(Icons.folder_open),
              ),
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            key: const Key('new-project-template'),
            initialValue: _template,
            decoration: InputDecoration(
              labelText: StudioStrings.t('project_open_screen.starter'),
            ),
            items: const [
              DropdownMenuItem(
                value: 'default_game',
                child: Text('Platformer'),
              ),
              DropdownMenuItem(value: 'topdown_game', child: Text('Top-down')),
              DropdownMenuItem(value: 'strategy_game', child: Text('Strategy')),
              DropdownMenuItem(value: 'idle_game', child: Text('Idle game')),
            ],
            onChanged: _creating
                ? null
                : (value) => setState(() => _template = value ?? _template),
          ),
          if (_creating) ...[
            const SizedBox(height: 12),
            Text(StudioStrings.t('project_open_screen.creating')),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 120),
              child: SingleChildScrollView(
                child: Text(
                  _error!,
                  key: const Key('create-project-error'),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ),
          ],
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: _creating ? null : () => Navigator.of(context).pop(),
        child: Text(StudioStrings.t('common.cancel')),
      ),
      FilledButton.icon(
        key: const Key('confirm-create-project'),
        onPressed: _creating ? null : _create,
        icon: _creating
            ? const SizedBox.square(
                dimension: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.add),
        label: Text(StudioStrings.t('project_open_screen.create')),
      ),
    ],
  );
}
