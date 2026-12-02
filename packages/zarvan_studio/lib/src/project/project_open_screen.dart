import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:zarvan_ui/zarvan_ui.dart';

import '../bootstrap/bootstrap_screen.dart';
import '../bootstrap/update_config.dart';
import '../prefs/recent_projects.dart';
import '../prefs/shortcuts.dart'
    show loadLocale, studioLocalesDir, studioPrefsFile;
import '../prefs/studio_preferences.dart';
import '../prefs/strings.dart';
import '../tools/documentation_screen.dart';
import '../tools/studio_settings_screen.dart';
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
    if (folder != null) _open(folder);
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
          SizedBox(
            width: 390,
            child: TextField(
              key: const Key('project-path'),
              controller: _path,
              onChanged: (value) =>
                  setState(() => _query = value.trim().toLowerCase()),
              onSubmitted: (value) {
                if (value.trim().isNotEmpty) _open(value.trim());
              },
              decoration: const InputDecoration(
                hintText: 'Search projects and templates…',
                prefixIcon: Icon(Icons.search),
              ),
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
        Text(
          'GOOD TO SEE YOU HERE',
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
            color: palette.accent,
            letterSpacing: 1.1,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          title,
          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: -0.8,
          ),
        ),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 620;
            final create = _actionCard(
              context,
              title: 'New project',
              icon: Icons.add,
              onPressed: _showCreateProject,
              preview: const _WorldPreview(variant: 0),
              highlight: true,
              key: const Key('create-project'),
            );
            final open = _actionCard(
              context,
              title: 'Open project',
              icon: Icons.folder_open_outlined,
              onPressed: () =>
                  _path.text.trim().isEmpty ? _openFolderPicker() : _open(),
              preview: const _FolderPreview(),
              key: const Key('open-project'),
            );
            if (compact) {
              return Column(
                children: [create, const SizedBox(height: 14), open],
              );
            }
            return Row(
              children: [
                Expanded(child: create),
                const SizedBox(width: 16),
                Expanded(child: open),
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
              : TextButton(
                  onPressed: () => _showSection('Projects'),
                  child: const Text('View all'),
                ),
        ),
        const SizedBox(height: 12),
        if (recent.isEmpty)
          SizedBox(
            key: const Key('project-entry-empty'),
            height: 148,
            child: ui.surface(
              padding: const EdgeInsets.all(18),
              child: _emptyProjects(context),
            ),
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final displayRecent = _activeSection == 'Projects'
                  ? recent
                  : recent.take(3).toList();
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
                  mainAxisExtent: 166,
                ),
                itemBuilder: (context, index) =>
                    _recentCard(context, displayRecent[index], index),
              );
            },
          ),
        const SizedBox(height: 18),
        _quickStartStrip(context),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _actionCard(
    BuildContext context, {
    required String title,
    required IconData icon,
    required VoidCallback onPressed,
    required Widget preview,
    bool highlight = false,
    Key? key,
  }) {
    final ui = context.zarvanUi;
    final palette = ZarvanDesktopPalette.of(context);
    return ui.surface(
      padding: EdgeInsets.zero,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: key,
          onTap: onPressed,
          borderRadius: BorderRadius.circular(9),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 108,
                child: ClipRRect(
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(9),
                  ),
                  child: preview,
                ),
              ),
              Container(
                height: 48,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: palette.elevated.withValues(alpha: .55),
                  border: Border(
                    top: BorderSide(
                      color: highlight ? palette.success : palette.border,
                      width: highlight ? 1.5 : 1,
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      icon,
                      color: highlight ? palette.success : palette.accent,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        title,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    Icon(
                      Icons.arrow_forward,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _recentCard(BuildContext context, String path, int index) {
    final ui = context.zarvanUi;
    final exists = Directory(path).existsSync();
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            key: Key('recent-$index'),
            onTap: () => _open(path),
            child: ui.surface(
              padding: EdgeInsets.zero,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(8),
                      ),
                      child: _WorldPreview(variant: index + 1),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                p.basename(path),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                exists
                                    ? path
                                    : '${StudioStrings.t('project_open_screen.missing_folder')} · $path',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.onSurfaceVariant,
                                    ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Icon(
                          Icons.schedule,
                          size: 14,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Positioned(
          right: 6,
          bottom: 8,
          child: IconButton(
            key: Key('remove-recent-$index'),
            tooltip: StudioStrings.t('project_open_screen.remove_recent'),
            onPressed: () => _forget(path),
            icon: const Icon(Icons.more_horiz, size: 19),
            visualDensity: VisualDensity.compact,
          ),
        ),
      ],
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

  Widget _quickStartStrip(BuildContext context) {
    return context.zarvanUi.surface(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final steps = const [
            _QuickStartCompactStep(number: '1', title: 'Create a project'),
            _QuickStartCompactStep(number: '2', title: 'Add game content'),
            _QuickStartCompactStep(number: '3', title: 'Play and iterate'),
          ];
          if (constraints.maxWidth < 720) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Quick start',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: _showCreateProject,
                      icon: const Icon(Icons.layers_outlined, size: 17),
                      label: const Text('Templates'),
                    ),
                  ],
                ),
                Wrap(spacing: 16, runSpacing: 8, children: steps),
              ],
            );
          }
          return Row(
            children: [
              const Text(
                'QUICK START',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
              ),
              const SizedBox(width: 18),
              for (final step in steps) ...[
                Expanded(child: step),
                const SizedBox(width: 12),
              ],
              TextButton.icon(
                onPressed: _showCreateProject,
                icon: const Icon(Icons.layers_outlined, size: 17),
                label: const Text('Templates'),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _StudioBrand extends StatelessWidget {
  const _StudioBrand();

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          gradient: const LinearGradient(
            colors: [Color(0xffa292ff), Color(0xff81f0c4)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: const Icon(
          Icons.change_history,
          color: Color(0xff11131a),
          size: 26,
        ),
      ),
      const SizedBox(width: 10),
      const Text(
        'ZARVAN\nSTUDIO',
        style: TextStyle(
          fontSize: 15,
          height: 1.05,
          fontWeight: FontWeight.w800,
          letterSpacing: .7,
        ),
      ),
    ],
  );
}

class _QuickStartCompactStep extends StatelessWidget {
  const _QuickStartCompactStep({required this.number, required this.title});

  final String number;
  final String title;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 22,
        height: 22,
        decoration: BoxDecoration(
          color: ZarvanDesktopPalette.of(context).success,
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: Text(
          number,
          style: const TextStyle(
            color: Color(0xff11131a),
            fontSize: 11,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      const SizedBox(width: 8),
      Text(title, style: Theme.of(context).textTheme.labelMedium),
    ],
  );
}

class _FolderPreview extends StatelessWidget {
  const _FolderPreview();

  @override
  Widget build(BuildContext context) {
    final palette = ZarvanDesktopPalette.of(context);
    return ColoredBox(
      color: palette.canvas,
      child: Center(
        child: Icon(
          Icons.folder_copy_outlined,
          size: 88,
          color: palette.accent.withValues(alpha: .85),
        ),
      ),
    );
  }
}

class _WorldPreview extends StatelessWidget {
  const _WorldPreview({required this.variant});
  final int variant;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _WorldPainter(variant),
    child: const SizedBox.expand(),
  );
}

class _WorldPainter extends CustomPainter {
  _WorldPainter(this.variant);
  final int variant;

  @override
  void paint(Canvas canvas, Size size) {
    final palettes = [
      [
        const Color(0xff162f60),
        const Color(0xff9a7bda),
        const Color(0xff83ebbf),
      ],
      [
        const Color(0xff20244f),
        const Color(0xff9b78de),
        const Color(0xffffc870),
      ],
      [
        const Color(0xff25563c),
        const Color(0xff7fbf66),
        const Color(0xffe5bf61),
      ],
      [
        const Color(0xff111e42),
        const Color(0xffec4bd9),
        const Color(0xff81f0c4),
      ],
    ];
    final colors = palettes[variant % palettes.length];
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [colors[0], Color.lerp(colors[0], colors[1], .55)!],
        ).createShader(rect),
    );
    final stars = Paint()..color = Colors.white.withValues(alpha: .72);
    for (var i = 0; i < 28; i++) {
      final x = (i * 67 % 997) / 997 * size.width;
      final y = (i * 43 % 541) / 541 * size.height * .62;
      canvas.drawCircle(Offset(x, y), i % 5 == 0 ? 1.8 : 1, stars);
    }
    canvas.drawCircle(
      Offset(size.width * .77, size.height * .28),
      size.height * .17,
      Paint()..color = const Color(0xffffe2bc).withValues(alpha: .9),
    );
    final far = Path()
      ..moveTo(0, size.height * .68)
      ..lineTo(size.width * .2, size.height * .48)
      ..lineTo(size.width * .35, size.height * .62)
      ..lineTo(size.width * .58, size.height * .43)
      ..lineTo(size.width * .74, size.height * .61)
      ..lineTo(size.width, size.height * .44)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      far,
      Paint()..color = Color.lerp(colors[0], colors[1], .4)!,
    );
    final ground = Path()
      ..moveTo(0, size.height * .77)
      ..lineTo(size.width * .16, size.height * .71)
      ..lineTo(size.width * .56, size.height * .76)
      ..lineTo(size.width * .72, size.height * .69)
      ..lineTo(size.width, size.height * .74)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      ground,
      Paint()..color = Color.lerp(colors[2], const Color(0xff1e2842), .2)!,
    );
    final grass = Paint()..color = colors[2];
    for (var i = 0; i < 22; i++) {
      final x = i / 21 * size.width;
      final y = size.height * (.73 + (i % 3) * .012);
      canvas.drawRect(
        Rect.fromLTWH(x, y, size.width * .018, size.height * .06),
        grass,
      );
    }
    final player = Rect.fromLTWH(
      size.width * .26,
      size.height * .52,
      size.width * .036,
      size.height * .2,
    );
    canvas.drawRect(player, Paint()..color = const Color(0xff182038));
    canvas.drawRect(
      Rect.fromLTWH(
        player.left + 2,
        player.top + 2,
        player.width - 4,
        player.height * .48,
      ),
      Paint()..color = const Color(0xffffc1a8),
    );
    canvas.drawRect(
      Rect.fromLTWH(
        player.left,
        player.top + player.height * .53,
        player.width,
        player.height * .47,
      ),
      Paint()..color = colors[1],
    );
  }

  @override
  bool shouldRepaint(covariant _WorldPainter oldDelegate) =>
      oldDelegate.variant != variant;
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
