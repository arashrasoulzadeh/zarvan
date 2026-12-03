import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:zarvan_ui/zarvan_ui.dart';

import '../bootstrap/bootstrap_screen.dart';
import '../bootstrap/update_config.dart';
import '../prefs/recent_projects.dart';
import '../prefs/shortcuts.dart' show loadLocale, studioPrefsFile;
import '../prefs/studio_preferences.dart';
import '../prefs/strings.dart';
import '../tools/documentation_screen.dart';
import '../tools/studio_settings_screen.dart';
import 'git_status.dart';
import 'create_project.dart';
import 'project_screen.dart';
import 'studio_project.dart';
import 'studio_desktop_windows.dart';
import 'studio_tool_paths.dart';

/// Opens a game project from a typed path, native folder picker, or recent list.
class ProjectOpenScreen extends StatefulWidget {
  /// Called with the project once it opens. The app passes [openProject];
  /// tests pass their own.
  final void Function(BuildContext context, StudioProject project) onOpened;

  /// Where the "Updates" window checks. Null reads `updates` from `studio_prefs.json`; tests
  /// pass their own so no real file or network is involved.
  final UpdateConfig? Function()? updateConfig;

  /// Prefs file for the recent-projects list. Null uses `~/.zarvan/studio_prefs.json`.
  final File? prefsFile;

  /// Opens Studio's other desktop tools when this page is hosted by the tool shell.
  final VoidCallback? onOpenTools;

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
    this.onOpenTools,
  });

  /// Opens the project's level list. Shared by the app and tests that don't
  /// need to override it.
  static Future<void> openProject(
    BuildContext context,
    StudioProject project, {
    VoidCallback? onOpenTools,
    File? prefsFile,
  }) async {
    if (await StudioDesktopWindows.openProject(project)) return;
    if (!context.mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ProjectScreen(
          project: project,
          prefsFile: prefsFile,
          gitRunner: runGit,
          onFocusHome: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => ProjectOpenScreen(
                prefsFile: prefsFile,
                onOpened: (homeContext, nextProject) => openProject(
                  homeContext,
                  nextProject,
                  onOpenTools: onOpenTools,
                  prefsFile: prefsFile,
                ),
                onOpenTools: onOpenTools,
              ),
            ),
          ),
        ),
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
  String _activeSection = 'Home';
  String _query = '';

  File get _prefs => widget.prefsFile ?? studioPrefsFile();

  String? get _defaultProjectDirectory {
    final value = StudioPreferences.read(_prefs)['defaultProjectDirectory'];
    return value is String && value.isNotEmpty ? value : null;
  }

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

  Future<void> _openFolderPicker() async {
    final folder = await getDirectoryPath();
    if (!mounted || folder == null) return;
    _open(folder);
  }

  /// Opens the updates window, or says why it cannot: with no server and key configured the
  /// studio makes no network requests at all.
  void _openUpdates() {
    final config = (widget.updateConfig ?? () => UpdateConfig.load(_prefs))();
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
            context.zarvanUi.button(
              variant: ZarvanActionVariant.primary,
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
    final toolPaths = StudioToolPaths.fromPreferences(_prefs);
    Future<CreateProjectResult> createConfiguredProject({
      required String name,
      required String template,
      required String outputDirectory,
    }) => runCreateProject(
      name: name,
      template: template,
      outputDirectory: outputDirectory,
      executable: toolPaths.zarvanCli ?? 'zarvan',
      environment: toolPaths.processEnvironment,
    );
    final createdPath = await showDialog<String>(
      context: context,
      builder: (context) => _CreateProjectDialog(
        createProject: widget.createProject ?? createConfiguredProject,
        initialDirectory: _defaultProjectDirectory,
      ),
    );
    if (createdPath != null && mounted) _open(createdPath);
  }

  void _showSection(String section) {
    if (section == 'Settings') {
      _openSettings();
      return;
    }
    if (section == 'Documentation') {
      Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const DocumentationScreen()),
      );
      return;
    }
    setState(() => _activeSection = section);
  }

  void _openSettings() {
    final locale = loadLocale(_prefs);
    final locales = <String>{'en', locale};
    final localeDirectory = studioLocalesDir();
    try {
      if (localeDirectory.existsSync()) {
        for (final file in localeDirectory.listSync()) {
          if (file is File && p.extension(file.path) == '.json') {
            locales.add(p.basenameWithoutExtension(file.path));
          }
        }
      }
    } on Object {
      // An unavailable locale directory only leaves English and the current choice.
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => StudioSettingsScreen(
          prefsFile: _prefs,
          availableLocales: locales.toList()..sort(),
          initialLocale: locale,
          initialThemeMode: StudioPreferences.themeMode.value,
          onLocaleChanged: (value) {
            StudioStrings.use(value, localesDir: studioLocalesDir());
            if (mounted) setState(() {});
          },
          onThemeChanged: (value) => StudioPreferences.themeMode.value = value,
          onOpenUpdates: _openUpdates,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget screen = Builder(builder: (context) => _buildShell(context));
    if (context.getInheritedWidgetOfExactType<ZarvanUiScope>() == null) {
      screen = ZarvanUiScope(
        components: const ZarvanDesktopComponents(),
        child: screen,
      );
    }
    if (Theme.of(context).extension<ZarvanDesktopPalette>() == null) {
      screen = Theme(
        data: ZarvanDesktopThemeData.dark.toThemeData(),
        child: screen,
      );
    }
    return screen;
  }

  Widget _buildShell(BuildContext context) {
    final ui = context.zarvanUi;
    return Scaffold(
      body: Row(
        children: [
          SizedBox(
            width: 220,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: ZarvanDesktopPalette.of(context).panel,
                border: Border(
                  right: BorderSide(color: Theme.of(context).dividerColor),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 22),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    child: _StudioBrand(),
                  ),
                  const SizedBox(height: 28),
                  for (final item in const [
                    ('Home', Icons.home_outlined),
                    ('Projects', Icons.folder_outlined),
                    ('Documentation', Icons.menu_book_outlined),
                    ('Settings', Icons.settings_outlined),
                  ])
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 3,
                      ),
                      child: ui.navigationItem(
                        ZarvanNavigationItem(
                          label: item.$1,
                          icon: item.$2,
                          selected: _activeSection == item.$1,
                          onPressed: () => _showSection(item.$1),
                        ),
                      ),
                    ),
                  const Spacer(),
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: ui.surface(
                      padding: const EdgeInsets.all(12),
                      child: const Row(
                        children: [
                          Icon(
                            Icons.auto_awesome,
                            color: Color(0xff81f0c4),
                            size: 18,
                          ),
                          SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              'Build worlds.\nShip games.',
                              style: TextStyle(fontSize: 12, height: 1.4),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ),
          Expanded(
            child: Column(
              children: [
                _topBar(context),
                Expanded(
                  child: SingleChildScrollView(
                    key: const Key('project-entry-scroll'),
                    padding: const EdgeInsets.fromLTRB(26, 20, 26, 22),
                    child: _homeContent(context),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _topBar(BuildContext context) {
    final ui = context.zarvanUi;
    return Container(
      height: 72,
      padding: const EdgeInsets.symmetric(horizontal: 28),
      decoration: BoxDecoration(
        color: ZarvanDesktopPalette.of(context).canvas,
        border: Border(
          bottom: BorderSide(color: Theme.of(context).dividerColor),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: ui.textField(
              key: const Key('project-path'),
              controller: _path,
              hintText: 'Search recent projects or enter a folder path…',
              prefixIcon: Icons.search,
              onChanged: (value) =>
                  setState(() => _query = value.trim().toLowerCase()),
              onSubmitted: (value) {
                if (value.trim().isNotEmpty) _open(value.trim());
              },
            ),
          ),
          const SizedBox(width: 8),
          ui.iconButton(
            icon: Icons.folder_open_outlined,
            tooltip: StudioStrings.t('project_open_screen.browse'),
            onPressed: _openFolderPicker,
          ),
          const Spacer(),
          ui.iconButton(
            icon: Icons.system_update_alt,
            tooltip: StudioStrings.t('bootstrap_screen.updates_and_downloads'),
            onPressed: _openUpdates,
          ),
          const SizedBox(width: 10),
          PopupMenuButton<String>(
            tooltip: 'Studio account and settings',
            onSelected: (value) {
              if (value == 'Tools') {
                widget.onOpenTools?.call();
              } else {
                _showSection(value);
              }
            },
            itemBuilder: (_) => [
              if (widget.onOpenTools != null)
                const PopupMenuItem(
                  value: 'Tools',
                  child: Text('Other Studio tools'),
                ),
              const PopupMenuItem(value: 'Settings', child: Text('Settings')),
            ],
            child: CircleAvatar(
              radius: 18,
              backgroundColor: ZarvanDesktopPalette.of(context).elevated,
              child: Icon(
                Icons.person_outline,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _homeContent(BuildContext context) {
    final ui = context.zarvanUi;
    final palette = ZarvanDesktopPalette.of(context);
    final recent = [
      for (final path in _recent)
        if (_query.isEmpty ||
            p.basename(path).toLowerCase().contains(_query) ||
            path.toLowerCase().contains(_query))
          path,
    ];
    final title = _activeSection == 'Projects'
        ? 'Your projects'
        : 'Create something playable.';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final heading = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'GOOD TO SEE YOU HERE',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: palette.accent,
                    letterSpacing: 1,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  title,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                  ),
                ),
              ],
            );
            final actions = Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                KeyedSubtree(
                  key: const Key('create-project'),
                  child: ui.button(
                    variant: ZarvanActionVariant.primary,
                    icon: Icons.add,
                    onPressed: _showCreateProject,
                    child: const Text('New project'),
                  ),
                ),
                KeyedSubtree(
                  key: const Key('open-project'),
                  child: ui.button(
                    variant: ZarvanActionVariant.secondary,
                    icon: Icons.folder_open_outlined,
                    onPressed: () => _path.text.trim().isEmpty
                        ? _openFolderPicker()
                        : _open(),
                    child: const Text('Open project'),
                  ),
                ),
              ],
            );
            return constraints.maxWidth < 760
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [heading, const SizedBox(height: 12), actions],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(child: heading),
                      const SizedBox(width: 20),
                      actions,
                    ],
                  );
          },
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Icon(
                Icons.error_outline,
                color: Theme.of(context).colorScheme.error,
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _error!,
                  key: const Key('open-error'),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 20),
        ui.sectionHeader(
          title: _query.isEmpty
              ? StudioStrings.t('project_open_screen.recent')
              : 'Search results',
          trailing: _activeSection == 'Projects'
              ? null
              : context.zarvanUi.button(
                  variant: ZarvanActionVariant.quiet,
                  onPressed: () => _showSection('Projects'),
                  child: const Text('View all'),
                ),
        ),
        const SizedBox(height: 8),
        if (recent.isEmpty)
          SizedBox(
            key: const Key('project-entry-empty'),
            height: 96,
            child: _emptyProjects(context),
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final displayRecent = _activeSection == 'Projects'
                  ? recent
                  : recent.take(6).toList();
              final columns = constraints.maxWidth >= 900
                  ? 3
                  : constraints.maxWidth >= 590
                  ? 2
                  : 1;
              return GridView.builder(
                key: const Key('recent-projects'),
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: displayRecent.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  mainAxisExtent: 92,
                ),
                itemBuilder: (context, index) =>
                    _recentCard(context, displayRecent[index], index),
              );
            },
          ),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _recentCard(BuildContext context, String path, int index) {
    final ui = context.zarvanUi;
    final exists = Directory(path).existsSync();
    final theme = Theme.of(context);
    final palette = ZarvanDesktopPalette.of(context);
    return Tooltip(
      message: path,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: Key('recent-$index'),
          borderRadius: BorderRadius.circular(10),
          onTap: () => _open(path),
          child: ui.surface(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: (exists ? palette.accent : theme.colorScheme.error)
                        .withValues(alpha: .14),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(
                    exists ? Icons.folder_outlined : Icons.folder_off_outlined,
                    size: 19,
                    color: exists ? palette.accent : theme.colorScheme.error,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.basename(path),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        exists
                            ? path
                            : StudioStrings.t(
                                'project_open_screen.missing_folder',
                              ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                KeyedSubtree(
                  key: Key('remove-recent-$index'),
                  child: context.zarvanUi.iconButton(
                    tooltip: StudioStrings.t(
                      'project_open_screen.remove_recent',
                    ),
                    onPressed: () => _forget(path),
                    icon: Icons.close,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _emptyProjects(BuildContext context) => Row(
    children: [
      Icon(
        Icons.videogame_asset_outlined,
        size: 34,
        color: ZarvanDesktopPalette.of(context).accent,
      ),
      const SizedBox(width: 14),
      Expanded(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              StudioStrings.t('project_open_screen.empty_title'),
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 4),
            Text(
              StudioStrings.t('project_open_screen.empty_help'),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

class _StudioBrand extends StatelessWidget {
  const _StudioBrand();

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Image.asset(
        'assets/branding/zarvan_logo.png',
        package: 'zarvan_flutter',
        width: 38,
        height: 38,
        filterQuality: FilterQuality.high,
        errorBuilder: (_, _, _) => Icon(
          Icons.diamond_outlined,
          color: Theme.of(context).colorScheme.primary,
          size: 30,
        ),
      ),
      const SizedBox(width: 10),
      const Text(
        'ZARVAN',
        style: TextStyle(
          fontSize: 16,
          height: 1,
          fontWeight: FontWeight.w800,
          letterSpacing: 1,
        ),
      ),
    ],
  );
}

class _CreateProjectDialog extends StatefulWidget {
  final Future<CreateProjectResult> Function({
    required String name,
    required String template,
    required String outputDirectory,
  })
  createProject;

  final String? initialDirectory;

  const _CreateProjectDialog({
    required this.createProject,
    this.initialDirectory,
  });

  @override
  State<_CreateProjectDialog> createState() => _CreateProjectDialogState();
}

class _CreateProjectDialogState extends State<_CreateProjectDialog> {
  final _name = TextEditingController();
  late final TextEditingController _directory = TextEditingController(
    text: widget.initialDirectory ?? '',
  );
  String _template = 'default_game';
  String? _error;
  bool _creating = false;
  bool _cliMissing = false;
  bool _installCommandCopied = false;

  @override
  void dispose() {
    _name.dispose();
    _directory.dispose();
    super.dispose();
  }

  Future<void> _browse() async {
    final directory = await getDirectoryPath();
    if (!mounted || directory == null) return;
    setState(() => _directory.text = directory);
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
      _cliMissing = false;
      _installCommandCopied = false;
    });
    late final CreateProjectResult result;
    try {
      result = await widget.createProject(
        name: name,
        template: _template,
        outputDirectory: outputDirectory,
      );
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _creating = false;
        _error = 'Project creation failed: $error';
      });
      return;
    }
    if (!mounted) return;
    if (result.succeeded) {
      Navigator.of(context).pop(p.join(outputDirectory, name));
      return;
    }
    setState(() {
      _creating = false;
      _cliMissing = result.cliNotFound;
      _error = result.output.isEmpty
          ? StudioStrings.t('project_open_screen.create_failed')
          : result.output;
    });
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.zarvanUi;
    return AlertDialog(
      key: const Key('create-project-dialog'),
      title: Text(StudioStrings.t('project_open_screen.create_project')),
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ui.textField(
              key: const Key('new-project-name'),
              controller: _name,
              hintText: 'my_game',
              labelText: StudioStrings.t('project_open_screen.project_name'),
              enabled: !_creating,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: ui.textField(
                    key: const Key('new-project-directory'),
                    controller: _directory,
                    hintText: '',
                    labelText: StudioStrings.t(
                      'project_open_screen.parent_folder',
                    ),
                    enabled: !_creating,
                  ),
                ),
                ui.iconButton(
                  tooltip: StudioStrings.t('project_open_screen.browse'),
                  onPressed: _creating ? null : _browse,
                  icon: Icons.folder_open,
                ),
              ],
            ),
            const SizedBox(height: 12),
            ui.select<String>(
              key: const Key('new-project-template'),
              value: _template,
              label: StudioStrings.t('project_open_screen.starter'),
              enabled: !_creating,
              options: const [
                ZarvanOption<String>(
                  value: 'default_game',
                  label: 'Platformer',
                ),
                ZarvanOption<String>(value: 'topdown_game', label: 'Top-down'),
                ZarvanOption<String>(value: 'strategy_game', label: 'Strategy'),
                ZarvanOption<String>(value: 'idle_game', label: 'Idle game'),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _template = value);
              },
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
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              ),
              if (_cliMissing) ...[
                const SizedBox(height: 8),
                const Text(
                  'Install the CLI once, then select Create again. If it is installed in a custom Pub cache, set its executable path in Settings > General.',
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    ui.button(
                      variant: ZarvanActionVariant.secondary,
                      icon: _installCommandCopied ? Icons.check : Icons.copy,
                      onPressed: () async {
                        await Clipboard.setData(
                          const ClipboardData(text: zarvanCliInstallCommand),
                        );
                        if (mounted) {
                          setState(() => _installCommandCopied = true);
                        }
                      },
                      child: Text(
                        _installCommandCopied
                            ? 'Install command copied'
                            : 'Copy install command',
                      ),
                    ),
                    ui.button(
                      variant: ZarvanActionVariant.secondary,
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const DocumentationScreen(
                            initialPage: 'docs/packages/zarvan_cli.md',
                          ),
                        ),
                      ),
                      icon: Icons.menu_book_outlined,
                      child: const Text('CLI guide'),
                    ),
                  ],
                ),
              ],
            ],
          ],
        ),
      ),
      actions: [
        ui.button(
          variant: ZarvanActionVariant.quiet,
          onPressed: _creating ? null : () => Navigator.of(context).pop(),
          child: Text(StudioStrings.t('common.cancel')),
        ),
        KeyedSubtree(
          key: const Key('confirm-create-project'),
          child: ui.button(
            variant: ZarvanActionVariant.primary,
            onPressed: _creating ? null : _create,
            icon: _creating ? null : Icons.add,
            child: _creating
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      const SizedBox(width: 8),
                      Text(StudioStrings.t('project_open_screen.creating')),
                    ],
                  )
                : Text(StudioStrings.t('project_open_screen.create')),
          ),
        ),
      ],
    );
  }
}
