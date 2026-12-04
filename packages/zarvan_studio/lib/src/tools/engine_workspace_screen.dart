import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:zarvan_ui/zarvan_ui.dart';
import 'package:yaml/yaml.dart';

import 'documentation_screen.dart';
import '../project/project_problems.dart';
import '../project/studio_project.dart';

/// A browsable overview of the engine packages bundled with the Studio.
class EngineWorkspaceScreen extends StatefulWidget {
  final String projectRoot;
  final StudioProject project;
  final VoidCallback onOpenManifest;
  final VoidCallback onOpenBuildConfig;
  final Future<void> Function() onGetPackages;
  final ValueChanged<String> onOpenTerminalCommand;
  final VoidCallback onOpenProblems;
  final ValueChanged<ProjectProblem> onOpenProblem;

  const EngineWorkspaceScreen({
    super.key,
    required this.projectRoot,
    required this.project,
    required this.onOpenManifest,
    required this.onOpenBuildConfig,
    required this.onGetPackages,
    required this.onOpenTerminalCommand,
    required this.onOpenProblems,
    required this.onOpenProblem,
  });

  @override
  State<EngineWorkspaceScreen> createState() => _EngineWorkspaceScreenState();
}

class _EngineWorkspaceScreenState extends State<EngineWorkspaceScreen> {
  final _search = TextEditingController();
  String _selectedGroup = 'All';
  late Future<_ProjectDependencies> _projectDependencies;
  late Future<List<ProjectProblem>> _projectProblems;

  @override
  void initState() {
    super.initState();
    _projectDependencies = _readProjectDependencies();
    _projectProblems = _readProjectProblems();
  }

  @override
  void didUpdateWidget(covariant EngineWorkspaceScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.projectRoot != widget.projectRoot) {
      _projectDependencies = _readProjectDependencies();
      _projectProblems = _readProjectProblems();
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  static const _groups = <_EngineGroup>[
    _EngineGroup(
      title: 'Foundation',
      description: 'The data and simulation layer everything else builds on.',
      modules: [
        _EngineModule(
          'Core',
          'ECS, worlds, physics primitives, content loading and game rules.',
          'docs/packages/zarvan_core.md',
          Icons.hub_outlined,
          'Pure Dart',
        ),
        _EngineModule(
          'Schema',
          'Component schemas and validation for authored game content.',
          'docs/packages/zarvan_schema.md',
          Icons.schema_outlined,
          'Pure Dart',
        ),
        _EngineModule(
          'Database',
          'Portable JSON collections, indexes, transactions and migrations.',
          'docs/packages/zarvan_database.md',
          Icons.storage_outlined,
          'Pure Dart',
        ),
      ],
    ),
    _EngineGroup(
      title: 'Game runtime',
      description: 'Rendering shell and reusable 2D gameplay systems.',
      modules: [
        _EngineModule(
          'Flutter runtime',
          'Scene lifecycle, rendering, camera, input, audio and save/load.',
          'docs/packages/zarvan_flutter.md',
          Icons.layers_outlined,
          'Flutter',
        ),
        _EngineModule(
          'Platformer',
          'Gravity, jumping, tile collision, combat and character animation.',
          'docs/packages/zarvan_platformer.md',
          Icons.sports_esports_outlined,
          'Gameplay',
        ),
        _EngineModule(
          'Strategy',
          'Turn-based setup, unit spawning and strategy game helpers.',
          'docs/packages/zarvan_strategy.md',
          Icons.grid_view_outlined,
          'Gameplay',
        ),
        _EngineModule(
          'Idle games',
          'Reusable widgets, controllers, sessions and save helpers.',
          'docs/packages/zarvan_idle.md',
          Icons.extension_outlined,
          'Gameplay',
        ),
        _EngineModule(
          'Quiz games',
          'Quiz sessions, progress and engine-drawn scenes.',
          'docs/packages/zarvan_quiz.md',
          Icons.quiz_outlined,
          'Gameplay',
        ),
        _EngineModule(
          'Achievements',
          'Validated catalogs, progress tracking and unlock events.',
          'docs/packages/zarvan_achievements.md',
          Icons.emoji_events_outlined,
          'Gameplay',
        ),
        _EngineModule(
          'Ads',
          'Consent-aware banner, interstitial and rewarded ad integration.',
          'docs/packages/zarvan_ads.md',
          Icons.campaign_outlined,
          'Integration',
        ),
        _EngineModule(
          'Analytics',
          'Game analytics client with launch sessions and offline event queues.',
          'docs/packages/zarvan_eye.md',
          Icons.insights_outlined,
          'Integration',
        ),
      ],
    ),
    _EngineGroup(
      title: 'Content & tooling',
      description: 'Create, validate, package and ship game content.',
      modules: [
        _EngineModule(
          'Assets',
          'Versioned asset archives, manifests, packs and remote range caches.',
          'docs/packages/zarvan_assets.md',
          Icons.folder_copy_outlined,
          'Content',
        ),
        _EngineModule(
          'Build pipelines',
          'Configurable build graphs, bounded parallel steps and run events.',
          'docs/packages/zarvan_build.md',
          Icons.account_tree_outlined,
          'Tooling',
        ),
        _EngineModule(
          'CLI',
          'Scaffold projects, upgrade dependencies and validate game content.',
          'docs/packages/zarvan_cli.md',
          Icons.terminal_outlined,
          'Tooling',
        ),
        _EngineModule(
          'Agent API',
          'MCP, REST and JSON-RPC access to registered game operations.',
          'docs/packages/zarvan_api.md',
          Icons.api_outlined,
          'Tooling',
        ),
        _EngineModule(
          'Studio extension API',
          'Register package-owned project pages, inspectors, graph nodes and Preview setup.',
          'docs/packages/zarvan_studio_api.md',
          Icons.extension_outlined,
          'Studio SDK',
        ),
        _EngineModule(
          'Ads Studio page',
          'Edit AdMob and Tapsell project settings from the Ads package page.',
          'docs/packages/zarvan_ads_studio.md',
          Icons.campaign_outlined,
          'Studio extension',
        ),
        _EngineModule(
          'Studio UI',
          'Reusable desktop components and the theme system used by Studio.',
          'docs/packages/zarvan_ui.md',
          Icons.dashboard_customize_outlined,
          'Flutter UI',
        ),
        _EngineModule(
          'Studio',
          'Desktop workspace for game projects, asset packs and data tools.',
          'docs/packages/zarvan_studio.md',
          Icons.desktop_windows_outlined,
          'Studio',
        ),
        _EngineModule(
          'Database Editor',
          'Inspect and edit project database snapshots from Studio.',
          'docs/packages/zarvan_db_editor.md',
          Icons.table_view_outlined,
          'Studio tool',
        ),
        _EngineModule(
          'Asset Viewer',
          'Browse and inspect the contents of .zarvanasset archives.',
          'docs/packages/zarvan_asset_viewer.md',
          Icons.perm_media_outlined,
          'Studio tool',
        ),
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final query = _search.text.trim().toLowerCase();
    final groups = _groups
        .where(
          (group) => _selectedGroup == 'All' || group.title == _selectedGroup,
        )
        .map((group) {
          final modules = group.modules.where((module) {
            if (query.isEmpty) return true;
            return '${module.title} ${module.description} ${module.docPath} ${module.kind}'
                .toLowerCase()
                .contains(query);
          }).toList();
          return _EngineGroup(
            title: group.title,
            description: group.description,
            modules: modules,
          );
        })
        .where((group) => group.modules.isNotEmpty)
        .toList();
    final visibleCount = groups.fold<int>(
      0,
      (total, group) => total + group.modules.length,
    );
    return ColoredBox(
      color: theme.colorScheme.surface,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final horizontalPadding = constraints.maxWidth < 760 ? 20.0 : 36.0;
          return ListView(
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              30,
              horizontalPadding,
              48,
            ),
            children: [
              _header(context),
              const SizedBox(height: 16),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(bottom: 12),
                leading: const Icon(Icons.tune_outlined),
                title: const Text('Project tools'),
                subtitle: const Text(
                  'Dependencies, content checks, run and build',
                ),
                children: [
                  _projectIntegration(context),
                  const SizedBox(height: 10),
                  _projectContentChecks(context),
                  const SizedBox(height: 10),
                  _runAndBuild(context),
                ],
              ),
              const SizedBox(height: 20),
              _moduleControls(context, visibleCount),
              const SizedBox(height: 10),
              for (final group in groups) ...[
                _groupHeading(context, group),
                const SizedBox(height: 8),
                _moduleList(context, group.modules),
                const SizedBox(height: 20),
              ],
              if (groups.isEmpty) _emptySearch(context),
            ],
          );
        },
      ),
    );
  }

  Future<List<ProjectProblem>> _readProjectProblems() =>
      Future(() => collectProjectProblems(widget.project));

  void _refreshProjectProblems() {
    setState(() => _projectProblems = _readProjectProblems());
  }

  Widget _projectContentChecks(BuildContext context) {
    final theme = Theme.of(context);
    final levelCount = widget.project.levelPaths().length;
    final graphCount = widget.project.graphPaths().length;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.dividerColor),
      ),
      child: FutureBuilder<List<ProjectProblem>>(
        future: _projectProblems,
        builder: (context, snapshot) {
          final problems = [...?snapshot.data]
            ..sort((a, b) {
              if (a.isError == b.isError) return a.file.compareTo(b.file);
              return a.isError ? -1 : 1;
            });
          final errors = problems.where((problem) => problem.isError).length;
          final warnings = problems.length - errors;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.fact_check_outlined,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Project content checks',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '$levelCount levels · $graphCount graphs',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (snapshot.connectionState != ConnectionState.waiting &&
                      snapshot.hasData)
                    context.zarvanUi.button(
                      variant: ZarvanActionVariant.quiet,
                      icon: Icons.list_alt_outlined,
                      onPressed: widget.onOpenProblems,
                      child: const Text('View all'),
                    ),
                  context.zarvanUi.iconButton(
                    icon: Icons.refresh,
                    tooltip: 'Refresh content checks',
                    onPressed: _refreshProjectProblems,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (snapshot.connectionState == ConnectionState.waiting)
                const LinearProgressIndicator(minHeight: 2)
              else if (snapshot.hasError)
                Text(
                  'Could not inspect project content: ${snapshot.error}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                )
              else if (problems.isEmpty)
                Row(
                  children: [
                    Icon(
                      Icons.check_circle_outline,
                      size: 18,
                      color: theme.colorScheme.tertiary,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'No level or graph issues found.',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                )
              else ...[
                Wrap(
                  spacing: 8,
                  children: [
                    _HealthBadge(
                      label: '$errors errors',
                      color: errors > 0
                          ? theme.colorScheme.error
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                    _HealthBadge(
                      label: '$warnings warnings',
                      color: warnings > 0
                          ? theme.colorScheme.tertiary
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                for (final problem in problems.take(3))
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      problem.isError
                          ? Icons.error_outline
                          : Icons.warning_amber_outlined,
                      size: 19,
                      color: problem.isError
                          ? theme.colorScheme.error
                          : theme.colorScheme.tertiary,
                    ),
                    title: Text(
                      problem.message,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(problem.file),
                    onTap: () => widget.onOpenProblem(problem),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }

  Future<_ProjectDependencies> _readProjectDependencies() async {
    final manifest = File(p.join(widget.projectRoot, 'pubspec.yaml'));
    if (!await manifest.exists()) {
      return const _ProjectDependencies(manifestFound: false);
    }
    final dependencies = <String>{};
    var flutterDeclared = false;
    String? manifestError;
    try {
      final decoded = loadYaml(await manifest.readAsString());
      if (decoded is! YamlMap) {
        manifestError = 'The manifest root must be a YAML mapping.';
      } else {
        final dependencyMap = decoded['dependencies'];
        if (dependencyMap != null && dependencyMap is! YamlMap) {
          manifestError = 'The dependencies section must be a YAML mapping.';
        } else if (dependencyMap is YamlMap) {
          flutterDeclared = dependencyMap.containsKey('flutter');
          for (final name in dependencyMap.keys) {
            if (name is String && name.startsWith('zarvan_')) {
              dependencies.add(name);
            }
          }
        }
      }
    } on Object catch (error) {
      manifestError = error.toString();
    }
    final packageConfig = File(
      p.join(widget.projectRoot, '.dart_tool', 'package_config.json'),
    );
    final buildConfig = File(p.join(widget.projectRoot, 'zarvan.build.yaml'));
    Set<String>? resolved;
    if (await packageConfig.exists()) {
      try {
        final decoded = jsonDecode(await packageConfig.readAsString()) as Map;
        final packages = decoded['packages'] as List<dynamic>;
        resolved = {
          for (final entry in packages)
            if (entry is Map && entry['name'] is String)
              (entry['name'] as String),
        }.where((name) => name.startsWith('zarvan_')).toSet();
      } on Object {
        resolved = null;
      }
    }
    return _ProjectDependencies(
      manifestFound: true,
      manifestError: manifestError,
      declared: dependencies,
      resolved: resolved,
      flutterDeclared: flutterDeclared,
      buildConfigFound: await buildConfig.exists(),
    );
  }

  Future<void> _getPackages() async {
    await widget.onGetPackages();
    if (!mounted) return;
    setState(() => _projectDependencies = _readProjectDependencies());
  }

  Widget _projectIntegration(BuildContext context) {
    final theme = Theme.of(context);
    final projectName = p.basename(widget.projectRoot);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.dividerColor),
      ),
      child: FutureBuilder<_ProjectDependencies>(
        future: _projectDependencies,
        builder: (context, snapshot) {
          final projectDependencies = snapshot.data;
          final dependencies =
              projectDependencies?.declared ?? const <String>{};
          final manifestFound = projectDependencies?.manifestFound ?? false;
          final declared = projectDependencies == null
              ? <_EngineModule>[]
              : [
                  for (final group in _groups)
                    for (final module in group.modules)
                      if (dependencies.contains(
                        p.basenameWithoutExtension(module.docPath),
                      ))
                        module,
                ];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final title = Row(
                    children: [
                      Icon(
                        Icons.folder_special_outlined,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Engine in $projectName',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              'Direct ZARVAN dependencies declared in pubspec.yaml',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                  final actions = Wrap(
                    spacing: 6,
                    children: [
                      context.zarvanUi.button(
                        variant: ZarvanActionVariant.secondary,
                        size: ZarvanActionSize.compact,
                        onPressed: manifestFound ? widget.onOpenManifest : null,
                        icon: Icons.description_outlined,
                        child: const Text('Manifest'),
                      ),
                      context.zarvanUi.button(
                        variant: ZarvanActionVariant.primary,
                        size: ZarvanActionSize.compact,
                        onPressed:
                            !manifestFound ||
                                snapshot.connectionState ==
                                    ConnectionState.waiting
                            ? null
                            : _getPackages,
                        icon: Icons.sync,
                        child: const Text('Get packages'),
                      ),
                    ],
                  );
                  return constraints.maxWidth < 760
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            title,
                            const SizedBox(height: 10),
                            Align(
                              alignment: Alignment.centerRight,
                              child: actions,
                            ),
                          ],
                        )
                      : Row(
                          children: [
                            Expanded(child: title),
                            actions,
                          ],
                        );
                },
              ),
              const SizedBox(height: 14),
              if (snapshot.connectionState == ConnectionState.waiting)
                const LinearProgressIndicator(minHeight: 2)
              else if (projectDependencies == null ||
                  !projectDependencies.manifestFound)
                Text(
                  'Could not find pubspec.yaml in this project.',
                  style: theme.textTheme.bodySmall,
                )
              else if (projectDependencies?.manifestError case final error?)
                Text(
                  'Could not read pubspec.yaml: $error',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                )
              else if (declared.isEmpty)
                Text(
                  'No direct ZARVAN package dependencies are declared yet.',
                  style: theme.textTheme.bodySmall,
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final module in declared)
                      ActionChip(
                        avatar: Icon(module.icon, size: 16),
                        label: Text(p.basenameWithoutExtension(module.docPath)),
                        onPressed: () => _openDocs(context, module.docPath),
                      ),
                    for (final name in dependencies)
                      if (!declared.any(
                        (module) =>
                            p.basenameWithoutExtension(module.docPath) == name,
                      ))
                        Chip(label: Text(name)),
                  ],
                ),
              if (manifestFound) ...[
                const SizedBox(height: 12),
                _packageResolutionStatus(
                  context,
                  dependencies,
                  projectDependencies!.resolved,
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _runAndBuild(BuildContext context) {
    final theme = Theme.of(context);
    return FutureBuilder<_ProjectDependencies>(
      future: _projectDependencies,
      builder: (context, snapshot) {
        final project = snapshot.data;
        final canRun =
            project?.manifestFound == true && project?.flutterDeclared == true;
        final hasBuildConfig = project?.buildConfigFound == true;
        return Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: theme.dividerColor),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final actions = Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  context.zarvanUi.button(
                    variant: ZarvanActionVariant.secondary,
                    size: ZarvanActionSize.compact,
                    onPressed: canRun
                        ? () => widget.onOpenTerminalCommand('flutter run')
                        : null,
                    icon: Icons.play_arrow,
                    child: const Text('Prepare run'),
                  ),
                  context.zarvanUi.button(
                    variant: ZarvanActionVariant.primary,
                    size: ZarvanActionSize.compact,
                    onPressed: hasBuildConfig
                        ? () => widget.onOpenTerminalCommand(
                            'zarvan build --json',
                          )
                        : null,
                    icon: Icons.build_outlined,
                    child: const Text('Prepare build'),
                  ),
                ],
              );
              final copy = Row(
                children: [
                  Icon(
                    Icons.rocket_launch_outlined,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Run & build',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          hasBuildConfig
                              ? 'Commands open in the project terminal for review before running.'
                              : 'Run the Flutter project, or add a build pipeline to enable builds.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
              final guide = hasBuildConfig
                  ? context.zarvanUi.button(
                      variant: ZarvanActionVariant.quiet,
                      size: ZarvanActionSize.compact,
                      onPressed: widget.onOpenBuildConfig,
                      icon: Icons.description_outlined,
                      child: const Text('Open zarvan.build.yaml'),
                    )
                  : context.zarvanUi.button(
                      variant: ZarvanActionVariant.quiet,
                      size: ZarvanActionSize.compact,
                      onPressed: () =>
                          _openDocs(context, 'docs/packages/zarvan_build.md'),
                      icon: Icons.menu_book_outlined,
                      child: const Text('Build pipeline guide'),
                    );
              return constraints.maxWidth < 820
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        copy,
                        const SizedBox(height: 12),
                        Align(alignment: Alignment.centerRight, child: actions),
                        Align(alignment: Alignment.centerRight, child: guide),
                      ],
                    )
                  : Row(
                      children: [
                        Expanded(child: copy),
                        actions,
                        const SizedBox(width: 4),
                        context.zarvanUi.iconButton(
                          icon: hasBuildConfig
                              ? Icons.description_outlined
                              : Icons.menu_book_outlined,
                          tooltip: hasBuildConfig
                              ? 'Open zarvan.build.yaml'
                              : 'Build pipeline guide',
                          onPressed: hasBuildConfig
                              ? widget.onOpenBuildConfig
                              : () => _openDocs(
                                  context,
                                  'docs/packages/zarvan_build.md',
                                ),
                        ),
                      ],
                    );
            },
          ),
        );
      },
    );
  }

  Widget _packageResolutionStatus(
    BuildContext context,
    Set<String> declared,
    Set<String>? resolved,
  ) {
    final theme = Theme.of(context);
    final resolvedPackages = resolved;
    final available = resolvedPackages == null
        ? 0
        : declared.where(resolvedPackages.contains).length;
    final missing = resolvedPackages == null
        ? <String>[]
        : declared.where((name) => !resolvedPackages.contains(name)).toList();
    missing.sort();
    final hasMissing = missing.isNotEmpty;
    final label = declared.isEmpty
        ? 'No direct ZARVAN package dependencies are declared.'
        : resolvedPackages == null
        ? 'Package resolution is unavailable. Run Get packages to refresh it.'
        : hasMissing
        ? '$available of ${declared.length} declared ZARVAN packages are resolved.'
        : 'All ${declared.length} declared ZARVAN packages are resolved.';
    final statusColor = hasMissing
        ? theme.colorScheme.error
        : theme.colorScheme.onSurfaceVariant;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              hasMissing
                  ? Icons.error_outline
                  : resolvedPackages == null && declared.isNotEmpty
                  ? Icons.info_outline
                  : Icons.fact_check_outlined,
              size: 17,
              color: statusColor,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                style: theme.textTheme.bodySmall?.copyWith(color: statusColor),
              ),
            ),
          ],
        ),
        if (hasMissing) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final name in missing)
                Chip(
                  avatar: Icon(
                    Icons.warning_amber_outlined,
                    size: 15,
                    color: theme.colorScheme.error,
                  ),
                  visualDensity: VisualDensity.compact,
                  label: Text(name),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _header(BuildContext context) {
    final theme = Theme.of(context);
    final title = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.memory_outlined, color: theme.colorScheme.primary, size: 26),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Engine', style: theme.textTheme.titleLarge),
              const SizedBox(height: 2),
              Text(
                'Browse packages and open their guides.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
    final actions = Wrap(
      spacing: 2,
      children: [
        context.zarvanUi.iconButton(
          tooltip: 'Package map',
          icon: Icons.widgets_outlined,
          onPressed: () => _openDocs(context, 'docs/packages.md'),
        ),
        context.zarvanUi.iconButton(
          tooltip: 'Architecture guide',
          icon: Icons.menu_book_outlined,
          onPressed: () => _openDocs(context, 'docs/concepts/architecture.md'),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) => constraints.maxWidth < 700
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: title),
                    actions,
                  ],
                ),
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: title),
                const SizedBox(width: 16),
                actions,
              ],
            ),
    );
  }

  Widget _moduleControls(BuildContext context, int visibleCount) {
    final options = [
      const ZarvanOption<String>(value: 'All', label: 'All packages'),
      for (final group in _groups)
        ZarvanOption<String>(value: group.title, label: group.title),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < 620;
        final search = Row(
          children: [
            Expanded(
              child: context.zarvanUi.textField(
                controller: _search,
                hintText: 'Search packages…',
                prefixIcon: Icons.search,
                onChanged: (_) => setState(() {}),
              ),
            ),
            if (_search.text.isNotEmpty)
              context.zarvanUi.iconButton(
                tooltip: 'Clear search',
                icon: Icons.close,
                onPressed: () {
                  _search.clear();
                  setState(() {});
                },
              ),
          ],
        );
        final filter = context.zarvanUi.select<String>(
          value: _selectedGroup,
          options: options,
          onChanged: (value) {
            if (value != null) setState(() => _selectedGroup = value);
          },
          label: 'Package group',
        );
        final controls = narrow
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [search, const SizedBox(height: 10), filter],
              )
            : Row(
                children: [
                  SizedBox(width: 360, child: search),
                  const SizedBox(width: 12),
                  SizedBox(width: 220, child: filter),
                ],
              );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            context.zarvanUi.sectionHeader(
              title: 'Engine packages',
              trailing: context.zarvanUi.badge(
                label: '$visibleCount',
                icon: Icons.extension_outlined,
              ),
            ),
            const SizedBox(height: 10),
            controls,
          ],
        );
      },
    );
  }

  Widget _groupHeading(BuildContext context, _EngineGroup group) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          group.title,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          group.description,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _moduleList(BuildContext context, List<_EngineModule> modules) =>
      context.zarvanUi.surface(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            for (final module in modules)
              context.zarvanUi.listRow(
                leading: Icon(
                  module.icon,
                  size: 18,
                  color: Theme.of(context).colorScheme.primary,
                ),
                title: module.title,
                subtitle: '${module.description} · ${module.kind}',
                trailing: const Icon(Icons.arrow_forward, size: 16),
                onPressed: () => _openDocs(context, module.docPath),
              ),
          ],
        ),
      );

  Widget _emptySearch(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 46),
      child: Column(
        children: [
          Icon(
            Icons.search_off_outlined,
            size: 36,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 10),
          Text('No engine packages match this search.'),
          context.zarvanUi.button(
            variant: ZarvanActionVariant.quiet,
            onPressed: () {
              _search.clear();
              setState(() => _selectedGroup = 'All');
            },
            child: const Text('Clear filters'),
          ),
        ],
      ),
    );
  }

  void _openDocs(BuildContext context, String path) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DocumentationScreen(initialPage: path),
      ),
    );
  }
}

class _EngineGroup {
  final String title;
  final String description;
  final List<_EngineModule> modules;

  const _EngineGroup({
    required this.title,
    required this.description,
    required this.modules,
  });
}

class _ProjectDependencies {
  final bool manifestFound;
  final String? manifestError;
  final Set<String> declared;
  final Set<String>? resolved;
  final bool flutterDeclared;
  final bool buildConfigFound;

  const _ProjectDependencies({
    required this.manifestFound,
    this.manifestError,
    this.declared = const {},
    this.resolved,
    this.flutterDeclared = false,
    this.buildConfigFound = false,
  });
}

class _EngineModule {
  final String title;
  final String description;
  final String docPath;
  final IconData icon;
  final String kind;

  const _EngineModule(
    this.title,
    this.description,
    this.docPath,
    this.icon,
    this.kind,
  );
}

class _HealthBadge extends StatelessWidget {
  final String label;
  final Color color;

  const _HealthBadge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(color: color),
      ),
    );
  }
}
