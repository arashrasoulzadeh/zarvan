import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:zarvan_ui/zarvan_ui.dart';
import 'package:zarvan_studio_api/zarvan_studio_api.dart';
import 'package:yaml/yaml.dart';

import 'documentation_screen.dart';
import '../project/project_problems.dart';
import '../project/studio_project.dart';
import '../prefs/strings.dart';

/// A browsable overview of the engine packages bundled with the Studio.
class EngineWorkspaceScreen extends StatefulWidget {
  final String projectRoot;
  final int projectManifestRevision;
  final StudioProject project;
  final VoidCallback onOpenManifest;
  final VoidCallback onOpenBuildConfig;
  final Future<void> Function() onGetPackages;
  final List<RegisteredStudioProjectPage> packagePages;
  final ValueChanged<RegisteredStudioProjectPage> onOpenPackagePage;
  final ValueChanged<String> onOpenTerminalCommand;
  final VoidCallback onOpenProblems;
  final ValueChanged<ProjectProblem> onOpenProblem;

  const EngineWorkspaceScreen({
    super.key,
    required this.projectRoot,
    required this.projectManifestRevision,
    required this.project,
    required this.onOpenManifest,
    required this.onOpenBuildConfig,
    required this.onGetPackages,
    required this.packagePages,
    required this.onOpenPackagePage,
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
  String _selectedProjectTool = 'dependencies';
  late Future<_ProjectDependencies> _projectDependencies;
  late Future<ProjectAudit> _projectAudit;

  @override
  void initState() {
    super.initState();
    _projectDependencies = _readProjectDependencies();
    _projectAudit = _readProjectAudit();
  }

  @override
  void didUpdateWidget(covariant EngineWorkspaceScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final projectChanged = oldWidget.projectRoot != widget.projectRoot;
    if (projectChanged ||
        oldWidget.projectManifestRevision != widget.projectManifestRevision) {
      _projectDependencies = _readProjectDependencies();
    }
    if (projectChanged) {
      _projectAudit = _readProjectAudit();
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
          'Ads Studio API',
          'Documentation for the Ads Studio companion package and extension setup.',
          'docs/packages/zarvan_ads_studio.md',
          Icons.campaign_outlined,
          'Studio extension API',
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
          (group) =>
              _selectedGroup == 'All' ||
              (_selectedGroup != 'Project tools' &&
                  group.title == _selectedGroup),
        )
        .map((group) {
          final modules = group.modules.where((module) {
            if (query.isEmpty) return true;
            return '${module.title} ${module.description} ${_localizedModuleDescription(module)} ${module.docPath} ${module.kind} ${_localizedModuleKind(module.kind)} ${_localizedGroupTitle(group.title)}'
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
    final projectPages =
        _selectedGroup == 'All' || _selectedGroup == 'Project tools'
        ? widget.packagePages.where((page) {
            if (query.isEmpty) return true;
            final description = page.page.descriptionFor(context) ?? '';
            final searchText = [
              page.ownerPackage,
              page.pluginName,
              page.page.id,
              page.page.titleFor(context),
              description,
            ].join(' ').toLowerCase();
            return searchText.contains(query);
          }).toList()
        : <RegisteredStudioProjectPage>[];
    projectPages.sort((a, b) {
      final ownerOrder = a.ownerPackage.toLowerCase().compareTo(
        b.ownerPackage.toLowerCase(),
      );
      if (ownerOrder != 0) return ownerOrder;
      final titleOrder = a.page.titleFor(context).toLowerCase().compareTo(
        b.page.titleFor(context).toLowerCase(),
      );
      if (titleOrder != 0) return titleOrder;
      final pluginOrder = a.pluginName.compareTo(b.pluginName);
      return pluginOrder != 0 ? pluginOrder : a.page.id.compareTo(b.page.id);
    });
    final visibleCount =
        projectPages.length +
        groups.fold<int>(
          0,
          (total, group) => total + group.modules.length,
        );
    return ColoredBox(
      color: theme.colorScheme.surface,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final horizontalPadding = constraints.maxWidth < 760 ? 20.0 : 36.0;
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1480),
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                  horizontalPadding,
                  22,
                  horizontalPadding,
                  28,
                ),
                children: [
                  _header(context),
                  const SizedBox(height: 16),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    childrenPadding: const EdgeInsets.only(bottom: 12),
                    leading: const Icon(Icons.tune_outlined),
                    title: Text(StudioStrings.t('engine.projectTools')),
                    subtitle: Text(
                      StudioStrings.t('engine.projectToolsSubtitle'),
                    ),
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _projectToolSelector(context),
                      ),
                      switch (_selectedProjectTool) {
                        'checks' => _projectContentChecks(context),
                        'runBuild' => _runAndBuild(context),
                        _ => _projectIntegration(context),
                      },
                    ],
                  ),
                  const SizedBox(height: 20),
                  _moduleControls(context, visibleCount),
                  if (projectPages.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    _projectPagesSection(context, projectPages),
                  ],
                  for (final group in groups)
                    _packageGroup(context, group),
                  if (groups.isEmpty && projectPages.isEmpty)
                    _emptySearch(context),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _projectToolSelector(BuildContext context) {
    final options = [
      ZarvanOption(
        value: 'dependencies',
        label: StudioStrings.t('engine.dependencies'),
        icon: Icons.extension_outlined,
      ),
      ZarvanOption(
        value: 'checks',
        label: StudioStrings.t('engine.contentChecks'),
        icon: Icons.fact_check_outlined,
      ),
      ZarvanOption(
        value: 'runBuild',
        label: StudioStrings.t('engine.runBuild'),
        icon: Icons.rocket_launch_outlined,
      ),
    ];
    void selectTool(String? value) {
      if (value != null && value != _selectedProjectTool) {
        setState(() => _selectedProjectTool = value);
      }
    }

    return LayoutBuilder(
      builder: (context, constraints) => constraints.maxWidth < 760
          ? context.zarvanUi.select<String>(
              key: const Key('engine-project-tool-selector'),
              value: _selectedProjectTool,
              options: options,
              label: StudioStrings.t('engine.projectTools'),
              onChanged: selectTool,
            )
          : context.zarvanUi.segmented<String>(
              key: const Key('engine-project-tool-selector'),
              options: options,
              value: _selectedProjectTool,
              onChanged: selectTool,
            ),
    );
  }

  Future<ProjectAudit> _readProjectAudit() {
    final project = widget.project;
    final schemas = StudioPlugins.schemas;
    final graphKinds = snapshotProjectGraphKinds();
    return Isolate.run(
      () => collectProjectAudit(
        project,
        schemas: schemas,
        graphKinds: graphKinds,
      ),
    );
  }

  void _refreshProjectProblems() {
    setState(() => _projectAudit = _readProjectAudit());
  }

  Widget _projectContentChecks(BuildContext context) {
    final theme = Theme.of(context);
    return context.zarvanUi.surface(
      padding: const EdgeInsets.all(14),
      child: FutureBuilder<ProjectAudit>(
        future: _projectAudit,
        builder: (context, snapshot) {
          final audit = snapshot.data;
          final problems = [...?audit?.problems]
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
                          StudioStrings.t('engine.contentChecks'),
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (audit case final content?)
                          Text(
                            StudioStrings.t('engine.levelGraphCounts', {
                              'levels': content.levelCount,
                              'graphs': content.graphCount,
                            }),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          )
                        else if (snapshot.hasError)
                          Text(
                            StudioStrings.t('engine.inspectFailed', {
                              'error': snapshot.error,
                            }),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.error,
                            ),
                          )
                        else
                          const SizedBox(
                            height: 2,
                            child: LinearProgressIndicator(minHeight: 2),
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
                      child: Text(StudioStrings.t('engine.viewAll')),
                    ),
                  context.zarvanUi.iconButton(
                    icon: Icons.refresh,
                    tooltip: StudioStrings.t('engine.refreshChecks'),
                    onPressed: _refreshProjectProblems,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (snapshot.connectionState == ConnectionState.waiting)
                const LinearProgressIndicator(minHeight: 2)
              else if (snapshot.hasError)
                Text(
                  StudioStrings.t('engine.inspectFailed', {
                    'error': snapshot.error,
                  }),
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
                      StudioStrings.t('engine.noIssues'),
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                )
              else ...[
                Wrap(
                  spacing: 8,
                  children: [
                    _HealthBadge(
                      label: StudioStrings.t('engine.errorCount', {
                        'count': errors,
                      }),
                      color: errors > 0
                          ? theme.colorScheme.error
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                    _HealthBadge(
                      label: StudioStrings.t('engine.warningCount', {
                        'count': warnings,
                      }),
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
    final projectPackages = <String>{};
    var flutterDeclared = false;
    String? manifestError;
    try {
      final decoded = loadYaml(await manifest.readAsString());
      if (decoded is! YamlMap) {
        manifestError = 'The manifest root must be a YAML mapping.';
      } else {
        for (final section in ['dependencies', 'dev_dependencies']) {
          final dependencyMap = decoded[section];
          if (dependencyMap != null && dependencyMap is! YamlMap) {
            manifestError = '$section must be a YAML mapping.';
            continue;
          }
          if (dependencyMap is YamlMap) {
            if (section == 'dependencies') {
              flutterDeclared = dependencyMap.containsKey('flutter');
            }
            for (final name in dependencyMap.keys) {
              if (name is! String) continue;
              projectPackages.add(name);
              if (name.startsWith('zarvan_')) {
                dependencies.add(name);
              }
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
      projectPackages: projectPackages,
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
    return context.zarvanUi.surface(
      padding: const EdgeInsets.all(14),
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
                              StudioStrings.t('engine.projectTitle', {
                                'project': projectName,
                              }),
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              StudioStrings.t('engine.directDependencies'),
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
                        child: Text(StudioStrings.t('engine.manifest')),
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
                        child: Text(StudioStrings.t('engine.getPackages')),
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
                              alignment: AlignmentDirectional.centerEnd,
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
                  StudioStrings.t('engine.noPubspec'),
                  style: theme.textTheme.bodySmall,
                )
              else if (projectDependencies?.manifestError case final error?)
                Text(
                  StudioStrings.t('engine.readPubspec', {'error': error}),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                )
              else if (declared.isEmpty)
                Text(
                  StudioStrings.t('engine.noDependencies'),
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
        return context.zarvanUi.surface(
          padding: const EdgeInsets.all(14),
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
                    child: Text(StudioStrings.t('engine.prepareRun')),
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
                    child: Text(StudioStrings.t('engine.prepareBuild')),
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
                          StudioStrings.t('engine.runBuild'),
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          hasBuildConfig
                              ? StudioStrings.t('engine.terminalReview')
                              : StudioStrings.t('engine.runFlutterAddPipeline'),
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
                      child: Text(StudioStrings.t('engine.openBuildConfig')),
                    )
                  : context.zarvanUi.button(
                      variant: ZarvanActionVariant.quiet,
                      size: ZarvanActionSize.compact,
                      onPressed: () =>
                          _openDocs(context, 'docs/packages/zarvan_build.md'),
                      icon: Icons.menu_book_outlined,
                      child: Text(StudioStrings.t('engine.buildGuide')),
                    );
              return constraints.maxWidth < 820
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        copy,
                        const SizedBox(height: 12),
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: actions,
                        ),
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: guide,
                        ),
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
                              ? StudioStrings.t('engine.openBuildConfig')
                              : StudioStrings.t('engine.buildGuide'),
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
        ? StudioStrings.t('engine.noDirectDependencies')
        : resolvedPackages == null
        ? StudioStrings.t('engine.resolutionUnavailable')
        : hasMissing
        ? StudioStrings.t('engine.someResolved', {
            'resolved': available,
            'total': declared.length,
          })
        : StudioStrings.t('engine.allResolved', {'count': declared.length});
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

  String _localizedGroupTitle(String title) => switch (title) {
    'Project tools' => StudioStrings.t('engine.group.projectTools'),
    'Foundation' => StudioStrings.t('engine.group.foundation'),
    'Game runtime' => StudioStrings.t('engine.group.runtime'),
    'Content & tooling' => StudioStrings.t('engine.group.content'),
    _ => title,
  };

  String _localizedGroupDescription(String title) => switch (title) {
    'Foundation' => StudioStrings.t('engine.group.foundationDescription'),
    'Game runtime' => StudioStrings.t('engine.group.runtimeDescription'),
    'Content & tooling' => StudioStrings.t('engine.group.contentDescription'),
    _ => title,
  };

  String _localizedModuleKind(String kind) => switch (kind) {
    'Pure Dart' => StudioStrings.t('engine.kind.pureDart'),
    'Flutter' => StudioStrings.t('engine.kind.flutter'),
    'Gameplay' => StudioStrings.t('engine.kind.gameplay'),
    'Integration' => StudioStrings.t('engine.kind.integration'),
    'Content' => StudioStrings.t('engine.kind.content'),
    'Tooling' => StudioStrings.t('engine.kind.tooling'),
    'Studio SDK' => StudioStrings.t('engine.kind.studioSdk'),
    'Studio extension' => StudioStrings.t('engine.kind.studioExtension'),
    'Flutter UI' => StudioStrings.t('engine.kind.flutterUi'),
    'Studio' => StudioStrings.t('engine.kind.studio'),
    'Studio tool' => StudioStrings.t('engine.kind.studioTool'),
    _ => kind,
  };

  String _localizedModuleDescription(_EngineModule module) =>
      StudioStrings.t(switch (module.docPath) {
        'docs/packages/zarvan_core.md' => 'engine.module.core',
        'docs/packages/zarvan_schema.md' => 'engine.module.schema',
        'docs/packages/zarvan_database.md' => 'engine.module.database',
        'docs/packages/zarvan_flutter.md' => 'engine.module.flutter',
        'docs/packages/zarvan_platformer.md' => 'engine.module.platformer',
        'docs/packages/zarvan_strategy.md' => 'engine.module.strategy',
        'docs/packages/zarvan_idle.md' => 'engine.module.idle',
        'docs/packages/zarvan_quiz.md' => 'engine.module.quiz',
        'docs/packages/zarvan_achievements.md' => 'engine.module.achievements',
        'docs/packages/zarvan_ads.md' => 'engine.module.ads',
        'docs/packages/zarvan_eye.md' => 'engine.module.analytics',
        'docs/packages/zarvan_assets.md' => 'engine.module.assets',
        'docs/packages/zarvan_build.md' => 'engine.module.build',
        'docs/packages/zarvan_cli.md' => 'engine.module.cli',
        'docs/packages/zarvan_api.md' => 'engine.module.agentApi',
        'docs/packages/zarvan_studio_api.md' => 'engine.module.studioApi',
        'docs/packages/zarvan_ads_studio.md' => 'engine.module.adsStudio',
        'docs/packages/zarvan_ui.md' => 'engine.module.studioUi',
        'docs/packages/zarvan_studio.md' => 'engine.module.studio',
        'docs/packages/zarvan_db_editor.md' => 'engine.module.databaseEditor',
        'docs/packages/zarvan_asset_viewer.md' => 'engine.module.assetViewer',
        _ => module.description,
      });

  Widget _projectPagesSection(
    BuildContext context,
    List<RegisteredStudioProjectPage> pages,
  ) => ExpansionTile(
    key: const PageStorageKey<String>('engine-package-pages'),
    tilePadding: EdgeInsets.zero,
    childrenPadding: const EdgeInsets.only(bottom: 14),
    leading: const Icon(Icons.extension_outlined),
    title: Text(StudioStrings.t('engine.projectPagesTitle')),
    subtitle: Text(StudioStrings.t('engine.projectPagesDescription')),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        context.zarvanUi.badge(
          label: '${pages.length}',
          icon: Icons.extension_outlined,
        ),
        const SizedBox(width: 8),
        const Icon(Icons.expand_more),
      ],
    ),
    children: [
      FutureBuilder<_ProjectDependencies>(
        future: _projectDependencies,
        builder: (context, snapshot) => _projectPagesGrid(
          context,
          pages,
          declaredPackages: snapshot.data?.declared,
        ),
      ),
    ],
  );

  Widget _packageGroup(BuildContext context, _EngineGroup group) {
    return ExpansionTile(
      key: PageStorageKey<String>('engine-package-group-${group.title}'),
      initiallyExpanded: _selectedGroup == group.title,
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: 14),
      leading: Icon(_groupIcon(group.title)),
      title: Text(_localizedGroupTitle(group.title)),
      subtitle: Text(
        _localizedGroupDescription(group.title),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          context.zarvanUi.badge(label: '${group.modules.length}'),
          const SizedBox(width: 8),
          const Icon(Icons.expand_more),
        ],
      ),
      children: [_moduleList(context, group.modules)],
    );
  }

  IconData _groupIcon(String title) => switch (title) {
    'Foundation' => Icons.hub_outlined,
    'Game runtime' => Icons.videogame_asset_outlined,
    'Content & tooling' => Icons.build_outlined,
    _ => Icons.widgets_outlined,
  };

  Widget _projectPagesGrid(
    BuildContext context,
    List<RegisteredStudioProjectPage> pages, {
    required Set<String>? declaredPackages,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 1280
                ? 4
                : constraints.maxWidth >= 900
                ? 3
                : constraints.maxWidth >= 620
                ? 2
                : 1;
            return GridView.builder(
              key: const Key('engine-project-pages'),
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: pages.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
                mainAxisExtent: 112,
              ),
              itemBuilder: (context, index) {
                final registered = pages[index];
                final title = registered.page.titleFor(context);
                final description =
                    registered.page.descriptionFor(context) ??
                    StudioStrings.t('project.packagePageFrom', {
                      'title': title,
                      'package': registered.ownerPackage,
                    });
                final setupBeforeInstall =
                    registered.page.showWhenDependencyMissing &&
                    declaredPackages != null &&
                    !declaredPackages.contains(registered.ownerPackage);
                return context.zarvanUi.catalogCard(
                  key: Key(
                    'engine-project-page-${registered.pluginName}-${registered.page.id}',
                  ),
                  icon: registered.page.icon,
                  title: title,
                  description: description,
                  category: registered.ownerPackage,
                  statusLabel: setupBeforeInstall
                      ? StudioStrings.t('project.setup')
                      : null,
                  onPressed: () => widget.onOpenPackagePage(registered),
                );
              },
            );
          },
        ),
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
              Text(
                StudioStrings.t('engine.title'),
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: 2),
              Text(
                StudioStrings.t('engine.browseGuides'),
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
          tooltip: StudioStrings.t('engine.packageMap'),
          icon: Icons.widgets_outlined,
          onPressed: () => _openDocs(context, 'docs/packages.md'),
        ),
        context.zarvanUi.iconButton(
          tooltip: StudioStrings.t('engine.architecture'),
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
      ZarvanOption<String>(
        value: 'All',
        label: StudioStrings.t('engine.allPackages'),
      ),
      ZarvanOption<String>(
        value: 'Project tools',
        label: StudioStrings.t('engine.group.projectTools'),
      ),
      for (final group in _groups)
        ZarvanOption<String>(
          value: group.title,
          label: _localizedGroupTitle(group.title),
        ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < 620;
        final search = Row(
          children: [
            Expanded(
              child: context.zarvanUi.textField(
                controller: _search,
                hintText: StudioStrings.t('engine.searchPackages'),
                prefixIcon: Icons.search,
                onChanged: (_) => setState(() {}),
              ),
            ),
            if (_search.text.isNotEmpty)
              context.zarvanUi.iconButton(
                tooltip: StudioStrings.t('engine.clearSearch'),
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
          label: StudioStrings.t('engine.packageGroup'),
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
              title: StudioStrings.t('engine.packageCount'),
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

  Widget _moduleList(BuildContext context, List<_EngineModule> modules) =>
      LayoutBuilder(
        builder: (context, constraints) {
          final columns = constraints.maxWidth >= 1280
              ? 4
              : constraints.maxWidth >= 900
              ? 3
              : constraints.maxWidth >= 620
              ? 2
              : 1;
          return GridView.builder(
            key: Key('engine-package-grid-${modules.first.docPath}'),
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: modules.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
              mainAxisExtent: 124,
            ),
            itemBuilder: (context, index) {
              final module = modules[index];
              return context.zarvanUi.catalogCard(
                key: Key('engine-package-${module.docPath}'),
                icon: module.icon,
                title: module.title,
                description: _localizedModuleDescription(module),
                category: _localizedModuleKind(module.kind),
                onPressed: () => _openDocs(context, module.docPath),
              );
            },
          );
        },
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
          Text(StudioStrings.t('engine.noSearchResults')),
          context.zarvanUi.button(
            variant: ZarvanActionVariant.quiet,
            onPressed: () {
              _search.clear();
              setState(() => _selectedGroup = 'All');
            },
            child: Text(StudioStrings.t('engine.clearFilters')),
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
  final Set<String> projectPackages;
  final Set<String>? resolved;
  final bool flutterDeclared;
  final bool buildConfigFound;

  const _ProjectDependencies({
    required this.manifestFound,
    this.manifestError,
    this.declared = const {},
    this.projectPackages = const {},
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
