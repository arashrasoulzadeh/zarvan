import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:zarvan_studio/studio_ui.dart';

import '../bootstrap/bootstrap_screen.dart';
import '../bootstrap/update_config.dart';
import '../prefs/recent_projects.dart';
import '../prefs/shortcuts.dart'
    show StudioAction, ShortcutMap, loadLocale, studioPrefsFile;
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

  /// Async form used by the standalone app so the opening indicator remains
  /// visible until its project window has been created.
  final Future<void> Function(BuildContext context, StudioProject project)?
  onOpenProject;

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
    this.onOpenProject,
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
                onOpenProject: (homeContext, nextProject) => openProject(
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
  final _pathFocus = FocusNode(debugLabel: 'project-home-search');
  String? _error;
  bool _openingProject = false;
  String _openingPath = '';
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
    _pathFocus.dispose();
    super.dispose();
  }

  void _focusProjectPath() => _pathFocus.requestFocus();

  Future<void> _openFolderPicker() async {
    final folder = await getDirectoryPath();
    if (!mounted || folder == null) return;
    _open(folder);
  }

  /// Opens the updates window, or says why it cannot: with no server and key configured the
  /// studio makes no network requests at all.
  void _openUpdates() {
    final config =
        (widget.updateConfig ?? () => UpdateConfig.resolve(_prefs))();
    if (config == null) {
      showDialog<void>(
        context: context,
        builder: (context) => Directionality(
          textDirection: StudioStrings.isRtl
              ? TextDirection.rtl
              : TextDirection.ltr,
          child: AlertDialog(
            key: const Key('updates-not-configured'),
            title: Text(
              StudioStrings.t(
                'project_open_screen.no_update_server_configured',
              ),
            ),
            content: Text(
              StudioStrings.t('project_open_screen.no_update_server_help'),
            ),
            actions: [
              context.zarvanUi.button(
                variant: ZarvanActionVariant.quiet,
                onPressed: () => Navigator.pop(context),
                child: Text(StudioStrings.t('common.cancel')),
              ),
              context.zarvanUi.button(
                variant: ZarvanActionVariant.primary,
                onPressed: () {
                  Navigator.pop(context);
                  _openSettings(initialSection: 'Updates');
                },
                child: Text(
                  StudioStrings.t('project_open_screen.open_update_settings'),
                ),
              ),
            ],
          ),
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

  Future<void> _open([String? path]) async {
    if (_openingProject) return;
    final target = (path ?? _path.text).trim();
    if (path != null) _path.text = target;
    if (target.isEmpty) return;
    setState(() {
      _openingProject = true;
      _openingPath = target;
      _error = null;
    });
    try {
      // Let the progress overlay paint before scanning large project folders.
      await Future<void>.delayed(const Duration(milliseconds: 80));
      final project = StudioProject.open(target);
      if (!mounted) return;
      rememberRecentProject(project.root, _prefs);
      setState(() {
        _recent = loadRecentProjects(_prefs);
        _error = null;
      });
      final openProject = widget.onOpenProject;
      if (openProject == null) {
        widget.onOpened(context, project);
      } else {
        await openProject(context, project);
      }
    } on ProjectOpenException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on Object catch (error) {
      if (mounted) {
        setState(
          () => _error = StudioStrings.t('studio.openProjectFailed', {
            'error': '$error',
          }),
        );
      }
    } finally {
      if (mounted) setState(() => _openingProject = false);
    }
  }

  void _forget(String path) {
    forgetRecentProject(path, _prefs);
    setState(() => _recent = loadRecentProjects(_prefs));
  }

  Future<void> _showCreateProject() async {
    final progress = ValueNotifier<String>('');
    var progressAvailable = true;
    CreateProjectPreflight inspectTools() {
      final preferences = StudioPreferences.read(_prefs);
      final rawCli = preferences['zarvanCliPath'];
      return inspectCreateProjectTools(
        toolPaths: StudioToolPaths.fromPreferences(_prefs),
        configuredCliPath: rawCli is String ? rawCli : null,
      );
    }

    Future<CreateProjectResult> createConfiguredProject({
      required String name,
      required String template,
      required String outputDirectory,
      required String organization,
      required CreateProjectCancellation cancellation,
    }) {
      // Re-read tool paths on every attempt so edits made in Settings during
      // an open dialog take effect immediately on retry.
      final toolPaths = StudioToolPaths.fromPreferences(_prefs);
      return runCreateProject(
        name: name,
        template: template,
        outputDirectory: outputDirectory,
        organization: organization,
        cancellation: cancellation,
        executable: toolPaths.zarvanCli ?? 'zarvan',
        environment: toolPaths.processEnvironment,
        onOutput: (chunk) {
          if (!progressAvailable) return;
          final next = progress.value + chunk;
          progress.value = next.length > 8000
              ? next.substring(next.length - 8000)
              : next;
        },
      );
    }

    late final String? createdPath;
    try {
      createdPath = await showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (context) => _CreateProjectDialog(
          onOpenToolSettings: () => _openSettings(initialSection: 'General'),
          inspectTools: widget.createProject == null ? inspectTools : null,
          createProject:
              ({
                required name,
                required template,
                required outputDirectory,
                required organization,
                required CreateProjectCancellation cancellation,
              }) => widget.createProject != null
              ? widget.createProject!(
                  name: name,
                  template: template,
                  outputDirectory: outputDirectory,
                )
              : createConfiguredProject(
                  name: name,
                  template: template,
                  outputDirectory: outputDirectory,
                  organization: organization,
                  cancellation: cancellation,
                ),
          initialDirectory: _defaultProjectDirectory,
          progressOutput: widget.createProject == null ? progress : null,
        ),
      );
    } finally {
      progressAvailable = false;
      progress.dispose();
    }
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

  Future<void> _openSettings({String initialSection = 'General'}) {
    final locale = loadLocale(_prefs);
    final locales = <String>{'en', 'fa', locale};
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
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => StudioSettingsScreen(
          prefsFile: _prefs,
          initialSection: initialSection,
          availableLocales: locales.toList()..sort(),
          initialLocale: locale,
          initialThemeMode: StudioPreferences.themeMode.value,
          onLocaleChanged: (value) {
            StudioStrings.use(value, localesDir: studioLocalesDir());
          },
          onLocaleApplied: (value) async {
            await StudioStrings.useAsync(value, localesDir: studioLocalesDir());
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
    return Directionality(
      textDirection: StudioStrings.isRtl
          ? TextDirection.rtl
          : TextDirection.ltr,
      child: screen,
    );
  }

  Widget _buildShell(BuildContext context) {
    final ui = context.zarvanUi;
    return CallbackShortcuts(
      bindings: ShortcutMap.current.bindings({
        StudioAction.find: _focusProjectPath,
      }),
      child: Focus(
        autofocus: true,
        child: Scaffold(
          body: Stack(
            children: [
              Row(
                children: [
                  SizedBox(
                    width: 220,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: ZarvanDesktopPalette.of(context).panel,
                        border: BorderDirectional(
                          end: BorderSide(
                            color: Theme.of(context).dividerColor,
                          ),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SizedBox(height: 22),
                          const Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 12,
                            ),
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
                                  label: StudioStrings.t(switch (item.$1) {
                                    'Home' => 'project_open_screen.home',
                                    'Projects' =>
                                      'project_open_screen.projects',
                                    'Documentation' =>
                                      'project_open_screen.documentation',
                                    _ => 'project_open_screen.settings',
                                  }),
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
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.auto_awesome,
                                    color: Color(0xff81f0c4),
                                    size: 18,
                                  ),
                                  SizedBox(width: 9),
                                  Expanded(
                                    child: Text(
                                      StudioStrings.t(
                                        'project_open_screen.tagline',
                                      ),
                                      style: TextStyle(
                                        fontSize: 12,
                                        height: 1.4,
                                      ),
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
              if (_openingProject) ...[
                ModalBarrier(
                  key: const Key('opening-project-barrier'),
                  dismissible: false,
                  color: Colors.black54,
                ),
                Center(
                  child: Card(
                    key: const Key('opening-project-progress'),
                    child: SizedBox(
                      width: 340,
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              StudioStrings.t('project_open_screen.opening'),
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              p.basename(_openingPath),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            const SizedBox(height: 18),
                            const LinearProgressIndicator(),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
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
              focusNode: _pathFocus,
              hintText: StudioStrings.t('project_open_screen.search_hint'),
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
          KeyedSubtree(
            key: const Key('open-updates'),
            child: ui.iconButton(
              icon: Icons.system_update_alt,
              tooltip: StudioStrings.t(
                'bootstrap_screen.updates_and_downloads',
              ),
              onPressed: _openUpdates,
            ),
          ),
          const SizedBox(width: 10),
          PopupMenuButton<String>(
            tooltip: StudioStrings.t('project_open_screen.account_settings'),
            onSelected: (value) {
              if (value == 'Tools') {
                widget.onOpenTools?.call();
              } else {
                _showSection(value);
              }
            },
            itemBuilder: (_) => [
              if (widget.onOpenTools != null)
                PopupMenuItem(
                  value: 'Tools',
                  child: Text(
                    StudioStrings.t('project_open_screen.other_tools'),
                  ),
                ),
              PopupMenuItem(
                value: 'Settings',
                child: Text(StudioStrings.t('project_open_screen.settings')),
              ),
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
    final title = StudioStrings.t(
      _activeSection == 'Projects'
          ? 'project_open_screen.your_projects'
          : 'project_open_screen.create_playable',
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final heading = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  StudioStrings.t('project_open_screen.greeting'),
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
                    child: Text(
                      StudioStrings.t('project_open_screen.new_project'),
                    ),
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
                    child: Text(
                      StudioStrings.t(
                        'project_open_screen.open_project_action',
                      ),
                    ),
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
              : StudioStrings.t('project_open_screen.search_results'),
          trailing: _activeSection == 'Projects'
              ? null
              : context.zarvanUi.button(
                  variant: ZarvanActionVariant.quiet,
                  onPressed: () => _showSection('Projects'),
                  child: Text(StudioStrings.t('project_open_screen.view_all')),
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
                  : constraints.maxWidth >= 500
                  ? 2
                  : 1;
              return GridView.builder(
                key: const Key('recent-projects'),
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: displayRecent.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 6,
                  mainAxisExtent: 66,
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
    final exists = Directory(path).existsSync();
    final theme = Theme.of(context);
    final palette = ZarvanDesktopPalette.of(context);
    return Tooltip(
      message: path,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: Key('recent-$index'),
          borderRadius: BorderRadius.circular(7),
          hoverColor: palette.accent.withValues(alpha: .08),
          onTap: () => _open(path),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(10, 6, 6, 6),
            child: Row(
              children: [
                Icon(
                  exists ? Icons.folder_outlined : Icons.folder_off_outlined,
                  size: 20,
                  color: exists ? palette.accent : theme.colorScheme.error,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.basename(path),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        exists
                            ? path
                            : StudioStrings.t(
                                'project_open_screen.missing_folder',
                              ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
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
    required String organization,
    required CreateProjectCancellation cancellation,
  })
  createProject;

  final String? initialDirectory;
  final ValueNotifier<String>? progressOutput;
  final Future<void> Function() onOpenToolSettings;
  final CreateProjectPreflight Function()? inspectTools;

  const _CreateProjectDialog({
    required this.createProject,
    required this.onOpenToolSettings,
    this.inspectTools,
    this.initialDirectory,
    this.progressOutput,
  });

  @override
  State<_CreateProjectDialog> createState() => _CreateProjectDialogState();
}

class _CreateProjectDialogState extends State<_CreateProjectDialog> {
  final _name = TextEditingController();
  final _organization = TextEditingController(text: 'com.example');
  late final TextEditingController _directory = TextEditingController(
    text: widget.initialDirectory ?? '',
  );
  String _template = 'default_game';
  String? _error;
  bool _creating = false;
  bool _cancelling = false;
  bool _cancelledError = false;
  CreateProjectCancellation? _cancellation;
  bool _cliMissing = false;
  bool _flutterMissing = false;
  bool _installCommandCopied = false;
  CreateProjectPreflight? _preflight;

  @override
  void initState() {
    super.initState();
    _preflight = widget.inspectTools?.call();
  }

  Future<void> _openToolSettings() async {
    await widget.onOpenToolSettings();
    if (!mounted) return;
    setState(() {
      _preflight = widget.inspectTools?.call();
    });
  }

  String get _templateDescription => switch (_template) {
    'default_game' => StudioStrings.t(
      'project_open_screen.template_platformer_help',
    ),
    'topdown_game' => StudioStrings.t(
      'project_open_screen.template_topdown_help',
    ),
    'strategy_game' => StudioStrings.t(
      'project_open_screen.template_strategy_help',
    ),
    'idle_game' => StudioStrings.t('project_open_screen.template_idle_help'),
    _ => '',
  };

  @override
  void dispose() {
    _name.dispose();
    _organization.dispose();
    _directory.dispose();
    super.dispose();
  }

  Future<void> _browse() async {
    final directory = await getDirectoryPath();
    if (!mounted || directory == null) return;
    setState(() => _directory.text = directory);
  }

  void _cancelCreation() {
    if (_cancelling) return;
    setState(() => _cancelling = true);
    _cancellation?.cancel();
  }

  Future<void> _create() async {
    final name = _name.text.trim();
    final organization = _organization.text.trim();
    final outputDirectory = _directory.text.trim();
    if (!RegExp(r'^[a-z][a-z0-9_]*$').hasMatch(name)) {
      setState(
        () => _error = StudioStrings.t('project_open_screen.invalid_name'),
      );
      return;
    }
    if (!RegExp(r'^[A-Za-z_][A-Za-z0-9_]*(\.[A-Za-z_][A-Za-z0-9_]*)+$')
        .hasMatch(organization)) {
      setState(
        () => _error = StudioStrings.t('project_open_screen.invalid_org'),
      );
      return;
    }
    if (outputDirectory.isEmpty || !Directory(outputDirectory).existsSync()) {
      setState(
        () => _error = StudioStrings.t('project_open_screen.invalid_directory'),
      );
      return;
    }
    final projectDirectory = p.join(outputDirectory, name);
    late final FileSystemEntityType targetType;
    try {
      targetType = FileSystemEntity.typeSync(
        projectDirectory,
        followLinks: false,
      );
    } on FileSystemException catch (error) {
      setState(
        () => _error = StudioStrings.t(
          'project_open_screen.inspect_location_failed',
          {'message': error.message},
        ),
      );
      return;
    }
    if (targetType != FileSystemEntityType.notFound) {
      setState(
        () => _error = StudioStrings.t(
          'project_open_screen.project_name_exists',
          {'name': name},
        ),
      );
      return;
    }

    widget.progressOutput?.value = '';
    setState(() {
      _creating = true;
      _cancelling = false;
      _cancelledError = false;
      _error = null;
      _cliMissing = false;
      _flutterMissing = false;
      _installCommandCopied = false;
    });
    final cancellation = CreateProjectCancellation();
    _cancellation = cancellation;
    late final CreateProjectResult result;
    try {
      result = await widget.createProject(
        name: name,
        template: _template,
        outputDirectory: outputDirectory,
        organization: organization,
        cancellation: cancellation,
      );
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _creating = false;
        _cancelling = false;
        _cancellation = null;
        _error = StudioStrings.t('project_open_screen.creation_error', {
          'error': error,
        });
      });
      return;
    }
    if (!mounted) return;
    _cancellation = null;
    if (result.cancelled) {
      setState(() {
        _creating = false;
        _cancelling = false;
        _cancelledError = true;
        _error = StudioStrings.t('project_open_screen.create_cancelled', {
          'path': projectDirectory,
        });
      });
      return;
    }
    if (result.succeeded) {
      setState(() => _creating = false);
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      Navigator.of(context).pop(p.join(outputDirectory, name));
      return;
    }
    setState(() {
      _creating = false;
      _cancelling = false;
      _cancelledError = false;
      _cliMissing = result.cliNotFound;
      _flutterMissing = result.flutterNotFound;
      _preflight = widget.inspectTools?.call();
      _error = result.output.isEmpty
          ? StudioStrings.t('project_open_screen.create_failed')
          : result.output;
    });
  }

  Widget _preflightCard(
    BuildContext context,
    ZarvanUiComponents ui,
    CreateProjectPreflight preflight,
  ) {
    final theme = Theme.of(context);
    final cliSourceLabel = switch (preflight.cliSource) {
      ZarvanCliSource.bundled => StudioStrings.t(
        'project_open_screen.preflight_source_bundled',
      ),
      ZarvanCliSource.configured => StudioStrings.t(
        'project_open_screen.preflight_source_configured',
      ),
      ZarvanCliSource.detected => StudioStrings.t(
        'project_open_screen.preflight_source_path',
      ),
      ZarvanCliSource.missing => '',
    };
    return KeyedSubtree(
      key: const Key('create-project-preflight'),
      child: ui.surface(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              StudioStrings.t('project_open_screen.preflight_title'),
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            _preflightRow(
              context,
              ok: preflight.hasCli,
              label: preflight.hasCli
                  ? StudioStrings.t('project_open_screen.preflight_cli_ready', {
                      'source': cliSourceLabel,
                    })
                  : StudioStrings.t(
                      'project_open_screen.preflight_cli_missing',
                    ),
            ),
            const SizedBox(height: 4),
            _preflightRow(
              context,
              ok: preflight.hasFlutter,
              label: preflight.hasFlutter
                  ? StudioStrings.t(
                      'project_open_screen.preflight_flutter_ready',
                    )
                  : StudioStrings.t(
                      'project_open_screen.preflight_flutter_missing',
                    ),
            ),
            const SizedBox(height: 8),
            ui.button(
              variant: ZarvanActionVariant.secondary,
              size: ZarvanActionSize.compact,
              icon: Icons.settings_outlined,
              onPressed: _creating ? null : _openToolSettings,
              child: Text(
                StudioStrings.t('project_open_screen.configure_tool_paths'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _preflightRow(
    BuildContext context, {
    required bool ok,
    required String label,
  }) {
    final color = ok
        ? Theme.of(context).colorScheme.primary
        : Theme.of(context).colorScheme.error;
    return Row(
      children: [
        Icon(
          ok ? Icons.check_circle_outline : Icons.warning_amber_outlined,
          size: 16,
          color: color,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(label, style: Theme.of(context).textTheme.bodySmall),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.zarvanUi;
    final screenSize = MediaQuery.sizeOf(context);
    final contentWidth = (screenSize.width - 64).clamp(280.0, 480.0).toDouble();
    final contentHeight = (screenSize.height * .62)
        .clamp(160.0, 480.0)
        .toDouble();
    final parentDirectory = _directory.text.trim();
    final projectName = _name.text.trim().isEmpty
        ? 'my_game'
        : _name.text.trim();
    final destination = parentDirectory.isEmpty
        ? null
        : p.join(parentDirectory, projectName);
    return PopScope(
      canPop: !_creating,
      child: AlertDialog(
        key: const Key('create-project-dialog'),
        title: Text(StudioStrings.t('project_open_screen.create_project')),
        content: SizedBox(
          width: contentWidth,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: contentHeight),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ui.textField(
                    key: const Key('new-project-name'),
                    controller: _name,
                    hintText: 'my_game',
                    labelText: StudioStrings.t(
                      'project_open_screen.project_name',
                    ),
                    enabled: !_creating,
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 12),
                  ui.textField(
                    key: const Key('new-project-organization'),
                    controller: _organization,
                    hintText: 'com.example',
                    labelText: StudioStrings.t(
                      'project_open_screen.organization',
                    ),
                    enabled: !_creating,
                    onChanged: (_) => setState(() {}),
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
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      ui.iconButton(
                        tooltip: StudioStrings.t('project_open_screen.browse'),
                        onPressed: _creating ? null : _browse,
                        icon: Icons.folder_open,
                      ),
                    ],
                  ),
                  if (destination != null) ...[
                    const SizedBox(height: 8),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.folder_outlined,
                              size: 18,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                StudioStrings.t(
                                  'project_open_screen.destination',
                                  {'path': destination},
                                ),
                                style: Theme.of(context).textTheme.bodySmall,
                                softWrap: true,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  ui.select<String>(
                    key: const Key('new-project-template'),
                    value: _template,
                    label: StudioStrings.t('project_open_screen.starter'),
                    enabled: !_creating,
                    options: [
                      ZarvanOption<String>(
                        value: 'default_game',
                        label: StudioStrings.t(
                          'project_open_screen.template_platformer',
                        ),
                      ),
                      ZarvanOption<String>(
                        value: 'topdown_game',
                        label: StudioStrings.t(
                          'project_open_screen.template_topdown',
                        ),
                      ),
                      ZarvanOption<String>(
                        value: 'strategy_game',
                        label: StudioStrings.t(
                          'project_open_screen.template_strategy',
                        ),
                      ),
                      ZarvanOption<String>(
                        value: 'idle_game',
                        label: StudioStrings.t(
                          'project_open_screen.template_idle',
                        ),
                      ),
                    ],
                    onChanged: (value) {
                      if (value != null) setState(() => _template = value);
                    },
                  ),
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.info_outline,
                        size: 16,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _templateDescription,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                        ),
                      ),
                    ],
                  ),
                  if (_preflight case final preflight?
                      when !preflight.ready) ...[
                    const SizedBox(height: 12),
                    _preflightCard(context, ui, preflight),
                  ],
                  if (_creating) ...[
                    const SizedBox(height: 12),
                    Text(StudioStrings.t('project_open_screen.creating')),
                    if (widget.progressOutput case final progressOutput?)
                      ValueListenableBuilder<String>(
                        valueListenable: progressOutput,
                        builder: (context, output, _) {
                          if (output.isEmpty) return const SizedBox.shrink();
                          return Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Container(
                              constraints: const BoxConstraints(maxHeight: 96),
                              decoration: BoxDecoration(
                                color: Theme.of(context)
                                    .colorScheme
                                    .surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: Theme.of(context).dividerColor,
                                ),
                              ),
                              child: Scrollbar(
                                child: SingleChildScrollView(
                                  reverse: true,
                                  padding: const EdgeInsets.all(8),
                                  child: SelectableText(
                                    output,
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(fontFamily: 'monospace'),
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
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
                            color: _cancelledError
                                ? Theme.of(context).colorScheme.onSurfaceVariant
                                : Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                    ),
                    if (_cliMissing) ...[
                      const SizedBox(height: 8),
                      Text(
                        StudioStrings.t('project_open_screen.cli_install_hint'),
                      ),
                      Wrap(
                        spacing: 8,
                        children: [
                          ui.button(
                            variant: ZarvanActionVariant.secondary,
                            icon: _installCommandCopied
                                ? Icons.check
                                : Icons.copy,
                            onPressed: () async {
                              await Clipboard.setData(
                                const ClipboardData(
                                  text: zarvanCliInstallCommand,
                                ),
                              );
                              if (mounted) {
                                setState(() => _installCommandCopied = true);
                              }
                            },
                            child: Text(
                              _installCommandCopied
                                  ? StudioStrings.t(
                                      'project_open_screen.install_command_copied',
                                    )
                                  : StudioStrings.t(
                                      'project_open_screen.copy_install_command',
                                    ),
                            ),
                          ),
                          ui.button(
                            variant: ZarvanActionVariant.secondary,
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const DocumentationScreen(
                                  initialPage: 'docs/packages/zarvan_tools.md',
                                ),
                              ),
                            ),
                            icon: Icons.menu_book_outlined,
                            child: Text(
                              StudioStrings.t('project_open_screen.cli_guide'),
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (_flutterMissing) ...[
                      const SizedBox(height: 8),
                      Text(
                        StudioStrings.t(
                          'project_open_screen.flutter_missing_hint',
                        ),
                      ),
                    ],
                    if (!_cancelledError) ...[
                      const SizedBox(height: 8),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: ui.button(
                          variant: ZarvanActionVariant.secondary,
                          icon: Icons.settings_outlined,
                          onPressed: _openToolSettings,
                          child: Text(
                            StudioStrings.t(
                              'project_open_screen.configure_tool_paths',
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ),
        actions: [
          ui.button(
            variant: ZarvanActionVariant.quiet,
            icon: _creating ? Icons.stop_circle_outlined : null,
            onPressed: _creating
                ? (_cancelling ? null : _cancelCreation)
                : () => Navigator.of(context).pop(),
            child: Text(
              _creating
                  ? _cancelling
                        ? StudioStrings.t(
                            'project_open_screen.stopping_creation',
                          )
                        : StudioStrings.t('project_open_screen.cancel_creation')
                  : StudioStrings.t('common.cancel'),
            ),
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
                        Text(
                          _cancelling
                              ? StudioStrings.t(
                                  'project_open_screen.stopping_creation',
                                )
                              : StudioStrings.t('project_open_screen.creating'),
                        ),
                      ],
                    )
                  : Text(StudioStrings.t('project_open_screen.create')),
            ),
          ),
        ],
      ),
    );
  }
}
