import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:zarvan_core/zarvan_core.dart' show Level, LevelDocument;
import 'package:zarvan_studio/studio_ui.dart';

import '../level/level_geometry.dart';
import '../prefs/strings.dart';
import 'studio_project.dart';

/// Project landing workspace shown after opening a game, before any document is
/// sent to its editor.
class ProjectExplorer extends StatefulWidget {
  const ProjectExplorer({
    super.key,
    required this.project,
    required this.levelPaths,
    this.refreshKey = 0,
    this.query = '',
    required this.selectedLevel,
    required this.onSelectLevel,
    required this.onOpenLevel,
    required this.onDuplicateLevel,
    required this.onCreateLevel,
    required this.onOpenFile,
    required this.onOpenEngineWorkspace,
    this.onOpenWorkspace,
    required this.onOpenFolder,
  });

  final StudioProject project;
  final List<String> levelPaths;
  final int refreshKey;
  final String query;
  final String? selectedLevel;
  final ValueChanged<String> onSelectLevel;
  final ValueChanged<String> onOpenLevel;
  final ValueChanged<String> onDuplicateLevel;
  final VoidCallback onCreateLevel;
  final ValueChanged<String> onOpenFile;
  final VoidCallback onOpenEngineWorkspace;
  final VoidCallback? onOpenWorkspace;
  final ValueChanged<String> onOpenFolder;

  @override
  State<ProjectExplorer> createState() => _ProjectExplorerState();
}

class _ProjectExplorerState extends State<ProjectExplorer> {
  late Future<_ProjectOverview> _overview;
  late String _loadedRoot;
  List<String> _loadedPaths = const [];

  @override
  void initState() {
    super.initState();
    _loadOverview();
  }

  @override
  void didUpdateWidget(covariant ProjectExplorer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.project.root != widget.project.root ||
        oldWidget.refreshKey != widget.refreshKey ||
        !_samePaths(oldWidget.levelPaths, widget.levelPaths)) {
      _loadOverview();
    }
  }

  bool _samePaths(List<String> first, List<String> second) {
    if (first.length != second.length) return false;
    for (var index = 0; index < first.length; index++) {
      if (first[index] != second[index]) return false;
    }
    return true;
  }

  void _loadOverview() {
    _loadedRoot = widget.project.root;
    _loadedPaths = List<String>.of(widget.levelPaths);
    _overview = _ProjectOverview.read(_loadedRoot, _loadedPaths);
  }

  @override
  Widget build(BuildContext context) {
    final needle = widget.query.trim().toLowerCase();
    return FutureBuilder<_ProjectOverview>(
      future: _overview,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: context.zarvanUi.emptyState(
              icon: Icons.folder_off_outlined,
              title: StudioStrings.t('explorer.loadFailed'),
              description: '${snapshot.error}',
              actionLabel: StudioStrings.t('common.retry'),
              onAction: () => setState(_loadOverview),
            ),
          );
        }
        final overview = snapshot.data;
        if (overview == null) {
          return Center(
            child: SizedBox(
              width: 260,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const LinearProgressIndicator(minHeight: 2),
                  const SizedBox(height: 12),
                  Text(StudioStrings.t('explorer.loading')),
                ],
              ),
            ),
          );
        }
        final levels = [
          for (final level in overview.levels)
            if (needle.isEmpty || level.path.toLowerCase().contains(needle))
              level,
        ];
        final current =
            levels
                .where((level) => level.path == widget.selectedLevel)
                .firstOrNull ??
            levels.firstOrNull;
        return LayoutBuilder(
          builder: (context, constraints) {
            final showInspector = constraints.maxWidth >= 700;
            return Row(
              children: [
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1320),
                      child: _ExplorerMain(
                        projectName: overview.name,
                        projectSubtitleKey: overview.subtitleKey,
                        has2dAssets: overview.hasLevelsDirectory,
                        isIdleProject: overview.isIdleProject,
                        configurationPath: overview.configurationPath,
                        updatedAt: overview.updatedAt,
                        folders: overview.folders,
                        levels: levels,
                        hasLevels: _loadedPaths.isNotEmpty,
                        query: needle,
                        selectedPath: current?.path,
                        onSelectLevel: widget.onSelectLevel,
                        onOpenLevel: widget.onOpenLevel,
                        onCreateLevel: widget.onCreateLevel,
                        onOpenFile: widget.onOpenFile,
                        onOpenEngineWorkspace: widget.onOpenEngineWorkspace,
                        onOpenWorkspace: widget.onOpenWorkspace,
                        onOpenFolder: widget.onOpenFolder,
                      ),
                    ),
                  ),
                ),
                if (showInspector && !overview.isIdleProject) ...[
                  VerticalDivider(
                    width: 1,
                    color: Theme.of(context).dividerColor,
                  ),
                  SizedBox(
                    width: 258,
                    child: _LevelDetails(
                      level: current,
                      onDuplicate: current == null
                          ? null
                          : () => widget.onDuplicateLevel(current.path),
                    ),
                  ),
                ],
              ],
            );
          },
        );
      },
    );
  }
}

class _ExplorerMain extends StatelessWidget {
  const _ExplorerMain({
    required this.projectName,
    required this.projectSubtitleKey,
    required this.has2dAssets,
    required this.isIdleProject,
    required this.configurationPath,
    required this.updatedAt,
    required this.folders,
    required this.levels,
    required this.hasLevels,
    required this.query,
    required this.selectedPath,
    required this.onSelectLevel,
    required this.onOpenLevel,
    required this.onCreateLevel,
    required this.onOpenFile,
    required this.onOpenEngineWorkspace,
    required this.onOpenWorkspace,
    required this.onOpenFolder,
  });

  final String projectName;
  final String projectSubtitleKey;
  final bool has2dAssets;
  final bool isIdleProject;
  final String? configurationPath;
  final DateTime updatedAt;
  final List<_ProjectFolder> folders;
  final List<_ProjectLevel> levels;
  final bool hasLevels;
  final String query;
  final String? selectedPath;
  final ValueChanged<String> onSelectLevel;
  final ValueChanged<String> onOpenLevel;
  final VoidCallback onCreateLevel;
  final ValueChanged<String> onOpenFile;
  final VoidCallback onOpenEngineWorkspace;
  final VoidCallback? onOpenWorkspace;
  final ValueChanged<String> onOpenFolder;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final accent = Theme.of(context).colorScheme.primary;
      final columns = constraints.maxWidth >= 1080
          ? 4
          : constraints.maxWidth >= 760
          ? 3
          : constraints.maxWidth >= 440
          ? 2
          : 1;
      return CustomScrollView(
        key: const Key('explorer-scroll'),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                Text(
                  projectName,
                  key: const Key('explorer-project-title'),
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -.5,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  StudioStrings.t(projectSubtitleKey),
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _MetaChip(
                      icon: Icons.videogame_asset_outlined,
                      label: StudioStrings.t('explorer.gameProject'),
                    ),
                    if (has2dAssets)
                      _MetaChip(
                        icon: Icons.grid_view_outlined,
                        label: StudioStrings.t('explorer.twoD'),
                      ),
                    _MetaChip(
                      icon: Icons.schedule_outlined,
                      label: StudioStrings.t('explorer.updatedAt', {
                        'time': _relativeTime(context, updatedAt),
                      }),
                    ),
                  ],
                ),
                if (onOpenWorkspace != null) ...[
                  const SizedBox(height: 12),
                  Align(alignment: Alignment.centerLeft, child: FilledButton.icon(
                    onPressed: onOpenWorkspace,
                    icon: const Icon(Icons.account_tree_outlined),
                    label: const Text('Open project workspace'),
                  )),
                ],
                if (isIdleProject && configurationPath != null) ...[
                  const SizedBox(height: 18),
                  _IdleProjectSetup(
                    configurationPath: configurationPath!,
                    onOpenConfiguration: onOpenFile,
                    onOpenEngineWorkspace: onOpenEngineWorkspace,
                  ),
                ],
                if (!isIdleProject || levels.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Icon(Icons.layers_outlined, color: accent, size: 20),
                      const SizedBox(width: 9),
                      Text(
                        StudioStrings.t('explorer.levels'),
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${levels.length}',
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurfaceVariant,
                            ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                ],
              ]),
            ),
          ),
          if (isIdleProject && levels.isEmpty)
            const SliverToBoxAdapter(child: SizedBox(height: 8))
          else if (levels.isEmpty && query.isNotEmpty && hasLevels)
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              sliver: SliverToBoxAdapter(
                child: context.zarvanUi.surface(
                  padding: const EdgeInsets.all(14),
                  child: SizedBox(
                    height: 72,
                    child: Center(
                      child: Text(
                        StudioStrings.t('explorer.noLevelMatches', {
                          'query': query,
                        }),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                ),
              ),
            )
          else if (levels.isEmpty)
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              sliver: SliverToBoxAdapter(
                child: _EmptyLevels(
                  onCreateLevel: onCreateLevel,
                  configurationPath: configurationPath,
                  onOpenConfiguration: onOpenFile,
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              sliver: SliverGrid(
                key: const Key('explorer-levels'),
                delegate: SliverChildBuilderDelegate(
                  (context, index) => _LevelCard(
                    level: levels[index],
                    selected: levels[index].path == selectedPath,
                    onSelect: () => onSelectLevel(levels[index].path),
                    onOpen: () => onOpenLevel(levels[index].path),
                  ),
                  childCount: levels.length,
                ),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  mainAxisExtent: 148,
                ),
              ),
            ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            sliver: SliverToBoxAdapter(
              child: ExpansionTile(
                key: const Key('explorer-project-files'),
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(bottom: 8),
                leading: Icon(Icons.folder_outlined, color: accent, size: 20),
                title: Text(
                  StudioStrings.t('explorer.projectFiles'),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                children: [
                  _ProjectFolders(folders: folders, onOpenFolder: onOpenFolder),
                ],
              ),
            ),
          ),
        ],
      );
    },
  );
}

class _LevelCard extends StatelessWidget {
  const _LevelCard({
    required this.level,
    required this.selected,
    required this.onSelect,
    required this.onOpen,
  });

  final _ProjectLevel level;
  final bool selected;
  final VoidCallback onSelect;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return KeyedSubtree(
      key: Key('explorer-level-${level.path}'),
      child: context.zarvanUi.previewCard(
        preview: Stack(
          fit: StackFit.expand,
          children: [
            CustomPaint(
              painter: _LevelPreviewPainter(level.geometry),
              child: const SizedBox.expand(),
            ),
            PositionedDirectional(
              end: 6,
              bottom: 6,
              child: KeyedSubtree(
                key: Key('explorer-open-${level.path}'),
                child: context.zarvanUi.button(
                  variant: ZarvanActionVariant.secondary,
                  size: ZarvanActionSize.compact,
                  icon: Icons.open_in_new,
                  onPressed: onOpen,
                  child: Text(StudioStrings.t('explorer.openLevel')),
                ),
              ),
            ),
          ],
        ),
        title: level.name,
        subtitle: level.mapSizeFor(context),
        selected: selected,
        onPressed: onSelect,
      ),
    );
  }
}

class _LevelDetails extends StatelessWidget {
  const _LevelDetails({required this.level, required this.onDuplicate});

  final _ProjectLevel? level;
  final VoidCallback? onDuplicate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final level = this.level;
    if (level == null) {
      return Center(
        child: Text(
          StudioStrings.t('explorer.selectLevel'),
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.image_outlined, color: theme.colorScheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  level.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              height: 112,
              child: CustomPaint(
                painter: _LevelPreviewPainter(level.geometry),
                child: const SizedBox.expand(),
              ),
            ),
          ),
          const SizedBox(height: 16),
          context.zarvanUi.metadataRow(
            ZarvanMetadataItem(
              label: StudioStrings.t('explorer.detail.path'),
              value: level.path,
              selectable: true,
            ),
          ),
          context.zarvanUi.metadataRow(
            ZarvanMetadataItem(
              label: StudioStrings.t('explorer.detail.size'),
              value: level.mapSizeFor(context),
            ),
          ),
          context.zarvanUi.metadataRow(
            ZarvanMetadataItem(
              label: StudioStrings.t('explorer.detail.entities'),
              value: '${level.entityCount}',
            ),
          ),
          context.zarvanUi.metadataRow(
            ZarvanMetadataItem(
              label: StudioStrings.t('explorer.detail.modified'),
              value: _relativeTime(context, level.modified),
            ),
          ),
          const Spacer(),
          KeyedSubtree(
            key: const Key('explorer-duplicate-level'),
            child: context.zarvanUi.button(
              variant: ZarvanActionVariant.secondary,
              icon: Icons.copy_outlined,
              onPressed: onDuplicate,
              child: Text(StudioStrings.t('explorer.duplicateLevel')),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProjectFolders extends StatelessWidget {
  const _ProjectFolders({required this.folders, required this.onOpenFolder});

  final List<_ProjectFolder> folders;
  final ValueChanged<String> onOpenFolder;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(7),
      child: context.zarvanUi.surface(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            for (final row in folders)
              KeyedSubtree(
                key: Key('explorer-folder-${row.path}'),
                child: context.zarvanUi.listRow(
                  leading: Icon(
                    row.icon,
                    color: theme.colorScheme.primary,
                    size: 19,
                  ),
                  title: StudioStrings.t(row.labelKey),
                  subtitle: StudioStrings.t('explorer.itemCount', {
                    'count': row.itemCount,
                  }),
                  trailing: Icon(
                    StudioStrings.isRtl
                        ? Icons.chevron_left
                        : Icons.chevron_right,
                    size: 18,
                  ),
                  onPressed: () => onOpenFolder(row.path),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _EmptyLevels extends StatelessWidget {
  const _EmptyLevels({
    required this.onCreateLevel,
    required this.configurationPath,
    required this.onOpenConfiguration,
  });

  final VoidCallback onCreateLevel;
  final String? configurationPath;
  final ValueChanged<String> onOpenConfiguration;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final compact = constraints.maxWidth < 520;
      final message = Row(
        children: [
          Icon(
            Icons.layers_clear_outlined,
            size: 28,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  StudioStrings.t('explorer.noLevels'),
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 4),
                Text(
                  StudioStrings.t('explorer.createLevelHelp'),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      );
      final createButton = KeyedSubtree(
        key: const Key('explorer-create-first-level'),
        child: context.zarvanUi.button(
          variant: ZarvanActionVariant.primary,
          icon: Icons.add,
          onPressed: onCreateLevel,
          child: Text(StudioStrings.t('project.createLevel')),
        ),
      );
      final actions = Wrap(
        spacing: 8,
        runSpacing: 8,
        alignment: WrapAlignment.end,
        children: [
          if (configurationPath case final path?)
            context.zarvanUi.button(
              variant: ZarvanActionVariant.secondary,
              icon: Icons.settings_outlined,
              onPressed: () => onOpenConfiguration(path),
              child: Text(StudioStrings.t('explorer.openGameConfig')),
            ),
          createButton,
        ],
      );

      return context.zarvanUi.surface(
        padding: const EdgeInsets.all(18),
        child: compact
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  message,
                  const SizedBox(height: 14),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: actions,
                  ),
                ],
              )
            : Row(
                children: [
                  Expanded(child: message),
                  const SizedBox(width: 12),
                  actions,
                ],
              ),
      );
    },
  );
}

class _IdleProjectSetup extends StatelessWidget {
  const _IdleProjectSetup({
    required this.configurationPath,
    required this.onOpenConfiguration,
    required this.onOpenEngineWorkspace,
  });

  final String configurationPath;
  final ValueChanged<String> onOpenConfiguration;
  final VoidCallback onOpenEngineWorkspace;

  @override
  Widget build(BuildContext context) => KeyedSubtree(
    key: const Key('explorer-idle-setup'),
    child: context.zarvanUi.surface(
      padding: const EdgeInsets.all(18),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 620;
          final summary = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.trending_up_outlined,
                size: 26,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      StudioStrings.t('explorer.idleSetupTitle'),
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      StudioStrings.t('explorer.idleSetupDescription'),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
          final actions = Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.end,
            children: [
              context.zarvanUi.button(
                variant: ZarvanActionVariant.primary,
                icon: Icons.data_object,
                onPressed: () => onOpenConfiguration(configurationPath),
                child: Text(StudioStrings.t('explorer.openIdleData')),
              ),
              context.zarvanUi.button(
                variant: ZarvanActionVariant.quiet,
                icon: Icons.memory_outlined,
                onPressed: onOpenEngineWorkspace,
                child: Text(StudioStrings.t('project.engineWorkspace')),
              ),
            ],
          );
          return compact
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [summary, const SizedBox(height: 14), actions],
                )
              : Row(
                  children: [
                    Expanded(child: summary),
                    const SizedBox(width: 16),
                    actions,
                  ],
                );
        },
      ),
    ),
  );
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) =>
      context.zarvanUi.badge(label: label, icon: icon);
}

class _ProjectLevel {
  const _ProjectLevel({
    required this.path,
    required this.modified,
    required this.entityCount,
    required this.geometry,
  });

  final String path;
  final DateTime modified;
  final int entityCount;
  final LevelGeometry? geometry;

  String get name => p.basenameWithoutExtension(path);

  String mapSizeFor(BuildContext context) {
    final map = geometry?.tileMap;
    return map == null
        ? StudioStrings.t('explorer.entityCount', {'count': entityCount})
        : StudioStrings.t('explorer.tileDimensions', {
            'cols': map.cols,
            'rows': map.rows,
          });
  }

  static Future<_ProjectLevel?> read(String root, String path) async {
    try {
      final file = File(p.join(root, path));
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map || !Level.looksLikeDocument(decoded)) return null;
      final document = LevelDocument.fromJson(decoded.cast<String, dynamic>());
      return _ProjectLevel(
        path: path,
        modified: await file.lastModified(),
        entityCount: document.entities.length,
        geometry: LevelGeometry.of(document),
      );
    } on Object {
      return null;
    }
  }
}

class _ProjectOverview {
  const _ProjectOverview({
    required this.name,
    required this.subtitleKey,
    required this.hasLevelsDirectory,
    required this.isIdleProject,
    required this.configurationPath,
    required this.updatedAt,
    required this.levels,
    required this.folders,
  });

  final String name;
  final String subtitleKey;
  final bool hasLevelsDirectory;
  final bool isIdleProject;
  final String? configurationPath;
  final DateTime updatedAt;
  final List<_ProjectLevel> levels;
  final List<_ProjectFolder> folders;

  static Future<_ProjectOverview> read(String root, List<String> paths) async {
    final loadedLevels = await Future.wait(
      paths.map((path) => _ProjectLevel.read(root, path)),
    );
    final levels = loadedLevels.whereType<_ProjectLevel>().toList();
    final levelsDirectoryExists = await _directoryExists(
      p.join(root, 'assets', 'levels'),
    );
    final idleGameExists = await _fileExists(
      p.join(root, 'assets', 'idle_game.json'),
    );
    final gameConfigExists = await _fileExists(
      p.join(root, 'assets', 'game_config.json'),
    );
    final folders = (await Future.wait(
      _ProjectFolder.definitions.map((definition) {
        return _ProjectFolder.read(root, definition);
      }),
    )).whereType<_ProjectFolder>().toList();

    var name = p.basename(root);
    final pubspec = File(p.join(root, 'pubspec.yaml'));
    try {
      final source = await pubspec.readAsString();
      final match = RegExp(
        r'^name:\s*([^\s#]+)',
        multiLine: true,
      ).firstMatch(source);
      if (match != null) name = match.group(1)!.replaceAll('_', ' ');
    } on Object {
      // The directory name remains a useful label when pubspec is missing.
    }

    var updatedAt = DateTime.fromMillisecondsSinceEpoch(0);
    if (levels.isNotEmpty) {
      updatedAt = levels
          .map((level) => level.modified)
          .reduce((first, second) => first.isAfter(second) ? first : second);
    } else {
      try {
        updatedAt = await pubspec.lastModified();
      } on Object {
        // Keep the explicit unknown date if the manifest is unavailable.
      }
    }

    return _ProjectOverview(
      name: name,
      subtitleKey: levelsDirectoryExists
          ? 'explorer.subtitle.platformer'
          : idleGameExists
          ? 'explorer.subtitle.idle'
          : gameConfigExists
          ? 'explorer.subtitle.strategy'
          : 'explorer.subtitle.game',
      hasLevelsDirectory: levelsDirectoryExists,
      isIdleProject: idleGameExists,
      configurationPath: idleGameExists
          ? 'assets/idle_game.json'
          : gameConfigExists
          ? 'assets/game_config.json'
          : null,
      updatedAt: updatedAt,
      levels: levels,
      folders: folders,
    );
  }

  static Future<bool> _directoryExists(String path) async {
    try {
      return await Directory(path).exists();
    } on Object {
      return false;
    }
  }

  static Future<bool> _fileExists(String path) async {
    try {
      return await File(path).exists();
    } on Object {
      return false;
    }
  }
}

class _ProjectFolderDefinition {
  const _ProjectFolderDefinition(this.labelKey, this.path, this.icon);

  final String labelKey;
  final String path;
  final IconData icon;
}

class _ProjectFolder {
  const _ProjectFolder({
    required this.labelKey,
    required this.path,
    required this.icon,
    required this.itemCount,
  });

  final String labelKey;
  final String path;
  final IconData icon;
  final int itemCount;

  static const definitions = [
    _ProjectFolderDefinition(
      'explorer.folder.assets',
      'assets',
      Icons.folder_outlined,
    ),
    _ProjectFolderDefinition(
      'explorer.folder.scripts',
      'lib',
      Icons.code_outlined,
    ),
    _ProjectFolderDefinition(
      'explorer.folder.graphs',
      'graphs',
      Icons.account_tree_outlined,
    ),
    _ProjectFolderDefinition(
      'explorer.folder.prefabs',
      'prefabs',
      Icons.widgets_outlined,
    ),
    _ProjectFolderDefinition(
      'explorer.folder.tests',
      'test',
      Icons.science_outlined,
    ),
  ];

  static Future<_ProjectFolder?> read(
    String root,
    _ProjectFolderDefinition definition,
  ) async {
    final directory = Directory(p.join(root, definition.path));
    try {
      if (!await directory.exists()) return null;
      var itemCount = 0;
      await for (final _ in directory.list(followLinks: false)) {
        itemCount++;
      }
      return _ProjectFolder(
        labelKey: definition.labelKey,
        path: definition.path,
        icon: definition.icon,
        itemCount: itemCount,
      );
    } on Object {
      return null;
    }
  }
}

class _LevelPreviewPainter extends CustomPainter {
  const _LevelPreviewPainter(this.geometry);

  final LevelGeometry? geometry;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xff262d46), Color(0xff151923)],
        ).createShader(bounds),
    );
    final gridPaint = Paint()
      ..color = const Color(0x18ffffff)
      ..strokeWidth = 1;
    final stepX = size.width / 12, stepY = size.height / 7;
    for (var x = 0.0; x <= size.width; x += stepX) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (var y = 0.0; y <= size.height; y += stepY) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final geometry = this.geometry;
    if (geometry == null) return;
    final map = geometry.tileMap;
    if (map != null) {
      final worldWidth = map.cols * map.tileWidth;
      final worldHeight = map.rows * map.tileHeight;
      if (worldWidth > 0 && worldHeight > 0) {
        final scale = (size.width * .86 / worldWidth)
            .clamp(0.0, size.height * .78 / worldHeight)
            .toDouble();
        final left = (size.width - worldWidth * scale) / 2;
        final top =
            size.height - map.rows * map.tileHeight * scale - size.height * .1;
        final tilePaint = Paint();
        for (var row = 0; row < map.rows; row++) {
          for (var col = 0; col < map.cols; col++) {
            final id = map.tileAt(col, row);
            if (id == 0) continue;
            tilePaint.color = map.oneWayTileIds.contains(id)
                ? const Color(0xff79c8ef)
                : map.solidTileIds.contains(id)
                ? const Color(0xff74d89e)
                : const Color(0xff9d8cff);
            canvas.drawRect(
              Rect.fromLTWH(
                left + col * map.tileWidth * scale,
                top + row * map.tileHeight * scale,
                map.tileWidth * scale,
                map.tileHeight * scale,
              ).deflate(.3),
              tilePaint,
            );
          }
        }
        final entityPaint = Paint()..color = const Color(0xffffca7a);
        for (final position in geometry.entityPositions.values) {
          final dx = left + (position.dx - geometry.tileOrigin.dx) * scale;
          final dy = top + (position.dy - geometry.tileOrigin.dy) * scale;
          canvas.drawCircle(
            Offset(dx, dy),
            (2.5 * scale).clamp(2.0, 5.0).toDouble(),
            entityPaint,
          );
        }
      }
    } else {
      final points = geometry.entityPositions.values.toList();
      final paint = Paint()..color = const Color(0xff81f0c4);
      for (var i = 0; i < points.length; i++) {
        final x = size.width * ((i + 1) / (points.length + 1));
        canvas.drawCircle(Offset(x, size.height * .62), 4, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_LevelPreviewPainter oldDelegate) =>
      oldDelegate.geometry != geometry;
}

String _relativeTime(BuildContext context, DateTime date) {
  if (date.millisecondsSinceEpoch == 0) {
    return StudioStrings.t('explorer.time.unknown');
  }
  final elapsed = DateTime.now().difference(date);
  if (elapsed.inMinutes < 1) return StudioStrings.t('explorer.time.now');
  if (elapsed.inHours < 1) {
    return StudioStrings.t('explorer.time.minutes', {
      'count': elapsed.inMinutes,
    });
  }
  if (elapsed.inDays < 1) {
    return StudioStrings.t('explorer.time.hours', {'count': elapsed.inHours});
  }
  if (elapsed.inDays < 30) {
    return StudioStrings.t('explorer.time.days', {'count': elapsed.inDays});
  }
  return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
}
