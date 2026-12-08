import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:path/path.dart' as p;

/// The studio's own text, looked up by key so it can be translated.
///
/// English lives here as the source of truth: a key with no translation (or a
/// translation file that is missing or broken) shows English, never a bare key. Other
/// languages are `<code>.json` files of `{ "key": "text" }` in the user's
/// `~/.zarvan/locales` folder, chosen by `locale` in `studio_prefs.json`, and override
/// bundled catalogs. They are registered through the engine's own [LocalizationManager],
/// so the studio and games share one mechanism. Screens are migrated to [t] incrementally;
/// text that has not been moved yet simply stays English.
class StudioStrings {
  StudioStrings._();

  static const Map<String, String> english = {
    'project.assets': 'Assets: sprite sheets, images, audio, prefabs',
    'project.assets.short': 'Assets',
    'project.newGraph': 'New graph',
    'project.newGraph.short': 'New',
    'project.createNew': 'Create new project content',
    'project.newGraph.dialogue': 'Dialogue / cutscene graph',
    'project.newGraph.behaviorTree': 'Behavior tree',
    'project.newGraph.stateMachine': 'State machine',
    'project.problems': 'Problems in levels and graphs',
    'project.problems.short': 'Problems',
    'project.search': 'Find in project (Cmd/Ctrl+Shift+F)',
    'project.search.short': 'Search',
    'project.searchHint': 'Search in project…',
    'project.tools': 'Tools',
    'project.gitChanges': 'Git changes',
    'project.pubGet.short': 'Get packages',
    'project.close': 'Close',
    'project.gitRefresh': 'Refresh git status',
    'git.title': 'Git changes',
    'git.empty': 'No changes in this project.',
    'git.noDiff': 'No textual diff for this file.',
    'git.message': 'Commit message',
    'git.commit': 'Commit all',
    'git.committed': 'Committed.',
    'git.commitFailed': 'Commit failed.',
    'git.status.added': 'added',
    'git.status.modified': 'modified',
    'git.status.deleted': 'deleted',
    'git.status.renamed': 'renamed',
    'git.status.untracked': 'untracked',
    'git.status.conflicted': 'conflicted',
    'git.status.semantics': 'Git change: {status}',
    'project.pubGet': 'Get packages (flutter pub get)',
    'project.pubGetDone': 'Packages are up to date',
    'project.pubGetFailed': 'flutter pub get failed',
    'terminal.title': 'Terminal',
    'terminal.hint': 'Command (runs in the project folder)',
    'terminal.run': 'Run',
    'terminal.kill': 'Stop command',
    'terminal.empty': 'Type a command and press Enter.',
    'terminal.diagnosticsTooltip': 'Open {count} command diagnostic(s)',
    'project.noFile': 'Pick a file on the left to open it.',
    'project.fileGone': 'That file no longer exists.',
    'project.searchFailed': 'Search failed: {error}',
    'project.searching': 'Searching…',
    'project.searchMatches': '{count} matches',
    'project.changedOnDisk': 'Changed on disk',
    'project.externalConflictBody':
        '{name} changed on disk while you have unsaved edits.',
    'project.unsaved': 'Unsaved changes',
    'project.saved': 'Saved',
    'project.returnExplorer': 'Return to Project Explorer',
    'project.noProblems': 'No problems in any level or graph',
    'project.problemCounts': '{errors} error(s), {warnings} warning(s)',
    'project.problemSource.level': 'level',
    'project.problemSource.graph': 'graph',
    'project.checkingProblems': 'Checking project content…',
    'project.problemsFailed': 'Could not check project content',
    'project.problemsScanFailed': 'Project checks failed: {error}',
    'project.refreshProblems': 'Refresh project checks',
    'project.containsChanges': 'Contains changes',
    'project.keepMineOverwrite': 'Keep mine and allow overwrite',
    'project.useDiskVersion': 'Use disk version',
    'project.confirmPackageDiscardTitle': 'Discard unsaved package page edits?',
    'project.confirmPackageDiscardBody':
        'Leaving this package page will discard changes that have not been saved.',
    'project.keepEditing': 'Keep editing',
    'project.discardContinue': 'Discard and continue',
    'project.confirmDocumentDiscardTitle': 'Discard unsaved changes?',
    'project.documentHasChanges': '{name} has unsaved changes.',
    'project.keepOpen': 'Keep open',
    'project.discardClose': 'Discard and close',
    'project.confirmWorkspaceLeaveTitle': 'Leave with unsaved changes?',
    'project.confirmWorkspaceLeaveBody':
        'An open document or visited package page has unsaved changes. They will be lost if you leave this project.',
    'project.stay': 'Stay in project',
    'project.leaveDiscard': 'Leave and discard',
    'project.createLevel': 'Create level',
    'project.levelName': 'Level name (.json)',
    'project.create': 'Create',
    'project.enterLevelName': 'Enter a level name.',
    'project.refreshFilesFailed': 'Could not refresh project files: {error}',
    'project.assetIndexFailed': 'Could not scan project assets: {error}',
    'project.levelExists': 'A level named "{name}" already exists.',
    'project.createLevelFailed': 'Could not create the level: {error}',
    'project.duplicateLevelFailed': 'Could not duplicate the level: {error}',
    'project.homeFocus': 'Show Home window (project stays open)',
    'project.backToProject': 'Back to project',
    'project.engineWorkspace': 'Engine workspace',
    'project.refreshFiles': 'Refresh project files',
    'project.collapseExplorer': 'Collapse Project Explorer',
    'project.expandExplorer': 'Expand Project Explorer',
    'project.files': 'Files',
    'project.workspace': 'Workspace',
    'project.filter.all': 'All',
    'project.filter.code': 'Code',
    'project.filter.levels': 'Levels',
    'project.filter.graphs': 'Graphs',
    'project.filter.images': 'Images',
    'project.filter.data': 'Data',
    'project.filter.other': 'Other',
    'explorer.gameProject': 'ZARVAN game project',
    'explorer.loading': 'Loading project overview…',
    'explorer.loadFailed': 'Could not load the project overview',
    'explorer.twoD': '2D',
    'explorer.updatedAt': 'Updated {time}',
    'explorer.levels': 'Levels',
    'explorer.noLevelMatches': 'No levels match "{query}".',
    'explorer.projectFiles': 'Project files',
    'explorer.openLevel': 'Open level',
    'explorer.selectLevel': 'Select a level to see its details.',
    'explorer.entityCount': '{count} entities',
    'explorer.detail.path': 'Path',
    'explorer.detail.size': 'Level size',
    'explorer.detail.entities': 'Entities',
    'explorer.detail.modified': 'Last modified',
    'explorer.duplicateLevel': 'Duplicate level',
    'explorer.folder.assets': 'Assets',
    'explorer.folder.scripts': 'Scripts',
    'explorer.folder.graphs': 'Graphs',
    'explorer.folder.prefabs': 'Prefabs',
    'explorer.folder.tests': 'Tests',
    'explorer.itemCount': '{count} items',
    'explorer.noLevels': 'No levels yet',
    'explorer.createLevelHelp': 'Create a level to start building your game.',
    'explorer.openGameConfig': 'Open game settings',
    'explorer.idleSetupTitle': 'Your idle game data',
    'explorer.idleSetupDescription':
        'Edit generators, upgrades, milestones, and rewards in the project configuration.',
    'explorer.openIdleData': 'Open idle game data',
    'explorer.tileDimensions': '{cols} × {rows} tiles',
    'explorer.subtitle.platformer': '2D game project',
    'explorer.subtitle.idle': 'Idle game project',
    'explorer.subtitle.strategy': 'Strategy game project',
    'explorer.subtitle.game': 'ZARVAN game project',
    'explorer.time.unknown': 'Unknown',
    'explorer.time.now': 'Just now',
    'explorer.time.minutes': '{count} min ago',
    'explorer.time.hours': '{count} hr ago',
    'explorer.time.days': '{count} days ago',
    'project.packages': 'Packages',
    'project.packagesCount': 'Packages ({count})',
    'project.noPackagePages': 'No package pages',
    'project.packagePagesNoMatches': 'No matching package pages',
    'project.searchPackagePages': 'Search package tools',
    'project.packagePagesHelp':
        'Project packages can add focused tools here, such as Ads settings.',
    'project.packagePageFrom': '{title} page from {package}',
    'project.packageToolsTitle': 'TOOLS FROM PROJECT PACKAGES',
    'project.packageToolsEmpty': 'No package tools available',
    'project.packageToolsChoose': 'Choose a package tool',
    'project.packageToolsHelp':
        'Select a tool from the Packages list to open its project page.',
    'project.packageToolsHint':
        'A package can add its own focused page when this project needs it.',
    'project.setup': 'Setup',
    'project.setupDependencyMissing':
        'Use this page to set up {package} before adding it to the project.',
    'project.reloadDisk': 'Reload from disk',
    'project.explorer': 'Explorer',
    'project.openDocuments': 'Open documents',
    'project.activeDocument': 'Active document',
    'project.closeTab': 'Close tab ({shortcut})',
    'project.closeOtherTabs': 'Close Other Tabs',
    'project.closeAllTabs': 'Close All Tabs',
    'project.confirmCloseDocumentsTitle': 'Discard unsaved document changes?',
    'project.confirmCloseDocumentsBody':
        'Closing these {count} tabs will discard their unsaved changes:',
    'project.atlas': 'Atlas {id}',
    'project.resizeExplorer': 'Resize Project Explorer',
    'project.gameStarting': 'Game is starting',
    'project.gameRunning': 'Game is running',
    'project.gameStopping': 'Game is stopping',
    'project.gameStopped': 'Game stopped',
    'project.gameExited': 'Game exited',
    'project.gameFailed': 'Game failed to start',
    'engine.projectTools': 'Project tools',
    'engine.projectToolsSubtitle':
        'Dependencies, content checks, run and build',
    'engine.contentChecks': 'Project content checks',
    'engine.levelGraphCounts': '{levels} levels · {graphs} graphs',
    'engine.viewAll': 'View all',
    'engine.refreshChecks': 'Refresh content checks',
    'engine.inspectFailed': 'Could not inspect project content: {error}',
    'engine.noIssues': 'No level or graph issues found.',
    'engine.errorCount': '{count} errors',
    'engine.warningCount': '{count} warnings',
    'engine.dependencies': 'Project dependencies',
    'engine.projectTitle': 'Engine in {project}',
    'engine.directDependencies':
        'Direct ZARVAN dependencies declared in pubspec.yaml',
    'engine.manifest': 'Manifest',
    'engine.getPackages': 'Get packages',
    'engine.noPubspec': 'Could not find pubspec.yaml in this project.',
    'engine.readPubspec': 'Could not read pubspec.yaml: {error}',
    'engine.noDependencies':
        'No direct ZARVAN package dependencies are declared yet.',
    'engine.prepareRun': 'Prepare run',
    'engine.prepareBuild': 'Prepare build',
    'engine.runBuild': 'Run & build',
    'engine.terminalReview':
        'Commands open in the project terminal for review before running.',
    'engine.runFlutterAddPipeline':
        'Run the Flutter project, or add a build pipeline to enable builds.',
    'engine.openBuildConfig': 'Open zarvan.build.yaml',
    'engine.buildGuide': 'Build pipeline guide',
    'engine.noDirectDependencies':
        'No direct ZARVAN package dependencies are declared.',
    'engine.resolutionUnavailable':
        'Package resolution is unavailable. Run Get packages to refresh it.',
    'engine.someResolved':
        '{resolved} of {total} declared ZARVAN packages are resolved.',
    'engine.allResolved': 'All {count} declared ZARVAN packages are resolved.',
    'engine.title': 'Engine',
    'engine.browseGuides': 'Browse packages and open their guides.',
    'engine.projectPagesTitle': 'Project package tools',
    'engine.projectPagesDescription':
        'Open feature pages contributed by packages in this project.',
    'engine.packageMap': 'Package map',
    'engine.architecture': 'Architecture guide',
    'engine.allPackages': 'All',
    'engine.searchPackages': 'Search packages…',
    'engine.clearSearch': 'Clear search',
    'engine.packageGroup': 'Filter by',
    'engine.packageCount': 'Engine results',
    'engine.noSearchResults': 'No results match this search.',
    'engine.clearFilters': 'Clear search and filter',
    'engine.group.projectTools': 'Project tools',
    'engine.group.foundation': 'Foundation',
    'engine.group.foundationDescription':
        'The data and simulation layer everything else builds on.',
    'engine.group.runtime': 'Game runtime',
    'engine.group.runtimeDescription':
        'Rendering shell and reusable 2D gameplay systems.',
    'engine.group.content': 'Content & tooling',
    'engine.group.contentDescription':
        'Create, validate, package and ship game content.',
    'engine.kind.pureDart': 'Pure Dart',
    'engine.kind.flutter': 'Flutter',
    'engine.kind.gameplay': 'Gameplay',
    'engine.kind.integration': 'Integration',
    'engine.kind.content': 'Content',
    'engine.kind.tooling': 'Tooling',
    'engine.kind.studioSdk': 'Studio SDK',
    'engine.kind.studioExtension': 'Studio extension',
    'engine.kind.flutterUi': 'Flutter UI',
    'engine.kind.studio': 'Studio',
    'engine.kind.studioTool': 'Studio tool',
    'engine.module.core':
        'ECS, worlds, physics primitives, content loading and game rules.',
    'engine.module.schema':
        'Component schemas and validation for authored game content.',
    'engine.module.database':
        'Portable JSON collections, indexes, transactions and migrations.',
    'engine.module.flutter':
        'Scene lifecycle, rendering, camera, input, audio and save/load.',
    'engine.module.physics':
        'Reusable 2D collision, movement, navigation and spatial queries.',
    'engine.module.rendering':
        'Render components, cameras, effects, lighting and shaders.',
    'engine.module.platformer':
        'Gravity, jumping, tile collision, combat and character animation.',
    'engine.module.strategy':
        'Turn-based setup, unit spawning and strategy game helpers.',
    'engine.module.idle':
        'Reusable widgets, controllers, sessions and save helpers.',
    'engine.module.quiz': 'Quiz sessions, progress and engine-drawn scenes.',
    'engine.module.factoryPuzzle':
        'Track routing, switches, assembly stations, waves and upgrades.',
    'engine.module.achievements':
        'Validated catalogs, progress tracking and unlock events.',
    'engine.manifestRootNotMapping': 'The manifest root must be a YAML mapping.',
    'engine.manifestSectionNotMapping': '{section} must be a YAML mapping.',
    'engine.module.ads':
        'Optional AdMob and Tapsell runtime integration for shipped games.',
    'engine.module.analytics':
        'Game analytics client with launch sessions and offline event queues.',
    'engine.module.assets':
        'Versioned asset archives, manifests, packs and remote range caches.',
    'engine.module.build':
        'Configurable build graphs, bounded parallel steps and run events.',
    'engine.module.cli':
        'Scaffold projects, upgrade dependencies and validate game content.',
    'engine.module.agentApi':
        'MCP, REST and JSON-RPC access to registered game operations.',
    'engine.module.studio':
        'Desktop workspace for game projects, asset packs and data tools.',
    'engine.module.databaseEditor':
        'Inspect and edit project database snapshots from Studio.',
    'engine.module.assetViewer':
        'Browse and inspect the contents of .zarvanasset archives.',
    'validation_panel.this_level_has_no_problems':
        'This level has no problems.',
    'validation_panel.no_problems': 'No problems',
    'validation_panel.problems_count':
        'Problems: {errors} error(s), {warnings} warning(s)',
    'project_screen.find_in_project': 'Find in project',
    'project_open_screen.open': 'Open',
    'project_open_screen.browse': 'Browse…',
    'project_open_screen.game_project_folder': 'Game project folder',
    'project_open_screen.open_project': 'Open project',
    'project_open_screen.create_project': 'Create project',
    'project_open_screen.project_name': 'Project name',
    'project_open_screen.organization': 'Organization / bundle ID',
    'project_open_screen.invalid_org':
        'Use a reverse-domain ID such as com.example or org.studio.game.',
    'project_open_screen.parent_folder': 'Create inside folder',
    'project_open_screen.destination': 'Project folder: {path}',
    'project_open_screen.starter': 'Starter template',
    'project_open_screen.create': 'Create and open',
    'project_open_screen.creating':
        'Generating the project and fetching its packages…',
    'project_open_screen.invalid_name':
        'Use lower_snake_case: start with a letter and use lowercase letters, numbers, or underscores.',
    'project_open_screen.invalid_directory':
        'Choose an existing folder where the new project can be created.',
    'project_open_screen.create_failed': 'Project creation failed.',
    'project_open_screen.cancel_creation': 'Stop creation',
    'project_open_screen.stopping_creation': 'Stopping…',
    'project_open_screen.create_cancelled':
        'Creation stopped. Files already created were kept at "{path}". Remove that folder before retrying.',
    'project_open_screen.recent': 'Recent projects',
    'project_open_screen.home': 'Home',
    'project_open_screen.projects': 'Projects',
    'project_open_screen.documentation': 'Documentation',
    'project_open_screen.settings': 'Settings',
    'project_open_screen.tagline': 'Build worlds.\nShip games.',
    'project_open_screen.search_hint':
        'Search recent projects or enter a folder path…',
    'project_open_screen.account_settings': 'Studio account and settings',
    'project_open_screen.other_tools': 'Other Studio tools',
    'project_open_screen.greeting': 'GOOD TO SEE YOU HERE',
    'project_open_screen.your_projects': 'Your projects',
    'project_open_screen.create_playable': 'Create something playable.',
    'project_open_screen.new_project': 'New project',
    'project_open_screen.open_project_action': 'Open project',
    'project_open_screen.search_results': 'Search results',
    'project_open_screen.view_all': 'View all',
    'project_open_screen.template_platformer': 'Platformer',
    'project_open_screen.template_topdown': 'Top-down',
    'project_open_screen.template_strategy': 'Strategy',
    'project_open_screen.template_idle': 'Idle game',
    'project_open_screen.template_platformer_help':
        'A side-scrolling platformer starter with a playable level and platformer systems.',
    'project_open_screen.template_topdown_help':
        'A top-down movement and pickup starter using only the core and Flutter packages.',
    'project_open_screen.template_strategy_help':
        'A turn-based skirmish starter with an AI opponent and zarvan_gameplay.',
    'project_open_screen.template_idle_help':
        'An incremental game starter configured from a single idle-game data file.',
    'project_open_screen.inspect_location_failed':
        'Could not inspect the selected location: {message}',
    'project_open_screen.project_name_exists':
        'A file or folder named "{name}" already exists in the selected location.',
    'project_open_screen.creation_error': 'Project creation failed: {error}',
    'project_open_screen.cli_install_hint':
        'Install the CLI once, then select Create again. If it is installed in a custom Pub cache, set its executable path in Settings > General.',
    'project_open_screen.install_command_copied': 'Install command copied',
    'project_open_screen.copy_install_command': 'Copy install command',
    'project_open_screen.cli_guide': 'CLI guide',
    'project_open_screen.configure_tool_paths':
        'Configure CLI and Flutter paths',
    'project_open_screen.preflight_title': 'Tool environment',
    'project_open_screen.preflight_cli_ready': 'ZARVAN CLI ready ({source})',
    'project_open_screen.preflight_cli_missing': 'ZARVAN CLI not found',
    'project_open_screen.preflight_flutter_ready': 'Flutter SDK ready',
    'project_open_screen.preflight_flutter_missing':
        'Flutter SDK not found — required by zarvan create',
    'project_open_screen.preflight_source_bundled': 'bundled',
    'project_open_screen.preflight_source_configured': 'configured',
    'project_open_screen.preflight_source_path': 'detected',
    'project_open_screen.flutter_missing_hint':
        'Set your Flutter SDK folder in Settings > General so project creation can run flutter create and pub get.',
    'studio_home.tools_title': 'Other Studio tools',
    'studio_home.asset_viewer': 'Asset Viewer',
    'studio_home.asset_viewer_help': 'Inspect .zarvanasset packs',
    'studio_home.database_editor': 'Database Editor',
    'studio_home.database_editor_help': 'Browse and edit JSON snapshots',
    'settings.title': 'Settings',
    'settings.back': 'Back to Studio',
    'settings.saved': 'All changes saved',
    'settings.unsaved': 'Unsaved changes',
    'settings.save': 'Save settings',
    'settings.section.general': 'General',
    'settings.section.appearance': 'Appearance',
    'settings.section.shortcuts': 'Shortcuts',
    'settings.section.updates': 'Updates',
    'settings.section_picker': 'Settings section',
    'settings.description.general':
        'Set the language, project location, and command-line tools.',
    'settings.description.appearance':
        'Choose how Studio looks on this device.',
    'settings.description.shortcuts':
        'Customize the keyboard commands used throughout Studio.',
    'settings.description.updates':
        'Manage secure update configuration and downloads.',
    'settings.leave.title': 'Leave without saving?',
    'settings.leave.body': 'Your Studio settings have unsaved changes.',
    'settings.leave.keep': 'Keep editing',
    'settings.leave.discard': 'Discard and leave',
    'settings.leave.save': 'Save and leave',
    'settings.save_failed': 'Could not save settings: {error}',
    'settings.language.title': 'Language',
    'settings.language.description': 'Choose the interface language.',
    'settings.language.label': 'Interface language',
    'settings.project_folder.title': 'Default project folder',
    'settings.project_folder.description':
        'New projects start here unless you choose another folder.',
    'settings.project_folder.hint': 'Choose a folder for new projects',
    'settings.cli.title': 'ZARVAN CLI executable',
    'settings.cli.description':
        'Optional full path for Create Project when Studio cannot inherit your terminal PATH.',
    'settings.cli.hint': 'Path to zarvan, or leave blank to search PATH',
    'settings.flutter.title': 'Flutter SDK',
    'settings.flutter.description':
        'Leave blank to auto-detect, or pin the SDK folder used for project creation, Get Packages, and terminal commands.',
    'settings.flutter.hint': 'Path to the Flutter SDK folder',
    'settings.theme.title': 'Theme',
    'settings.theme.description':
        'Use the dark or light palette, or follow macOS.',
    'settings.theme.system': 'System',
    'settings.theme.dark': 'Dark',
    'settings.theme.light': 'Light',
    'settings.accent.title': 'Accent palette',
    'settings.accent.description': 'ZARVAN violet with mint highlights.',
    'settings.studio_default': 'Studio default',
    'settings.shortcuts.title': 'Keyboard shortcuts',
    'settings.shortcuts.description':
        'Use mod for Command on macOS and Control elsewhere. Level tools also accept single keys such as v, delete, escape, and arrow names.',
    'settings.shortcuts.reset_help':
        'Restore every editor shortcut to its Studio default.',
    'settings.shortcuts.reset': 'Reset defaults',
    'settings.updates.title': 'Secure updates',
    'settings.updates.description':
        'Studio only checks an update source when its manifest URL and verification key are configured.',
    'settings.updates.none': 'No update source configured',
    'settings.updates.configured': 'A signed update source is configured',
    'settings.updates.open': 'Open update center',
    'settings.updates.clear': 'Clear update source',
    'settings.updates.url_label': 'Manifest URL',
    'settings.updates.url_hint':
        'https://updates.example.com/studio/manifest.json',
    'settings.updates.key_label': 'Publisher public key',
    'settings.updates.key_hint': 'Base64-encoded Ed25519 public key',
    'settings.updates.key_help':
        'Use the publisher’s 32-byte public key. Studio verifies signed manifests before it installs any update. Save settings to activate this source.',
    'settings.updates.required':
        'Enter both the manifest URL and public key, or clear both to disable updates.',
    'settings.updates.bad_url': 'Enter a valid HTTP or HTTPS manifest URL.',
    'settings.updates.bad_key':
        'The public key must be valid Base64 encoding of exactly 32 bytes.',
    'settings.preferences.title': 'Preferences location',
    'settings.preferences.body':
        'Settings are stored per user, outside game projects.',
    'settings.browse': 'Browse',
    'settings.shortcut.save': 'Save current work',
    'settings.shortcut.closeDocument': 'Close active document',
    'settings.shortcut.nextDocument': 'Select next open document',
    'settings.shortcut.previousDocument': 'Select previous open document',
    'settings.shortcut.find': 'Find or search',
    'settings.shortcut.replace': 'Find and replace in file',
    'settings.shortcut.searchProject': 'Search the whole project',
    'settings.shortcut.levelUndo': 'Undo level edit',
    'settings.shortcut.levelRedo': 'Redo level edit',
    'settings.shortcut.levelDuplicate': 'Duplicate selected objects',
    'settings.shortcut.levelDelete': 'Delete selected objects',
    'settings.shortcut.levelSelectAll': 'Select visible objects',
    'settings.shortcut.levelToggleGrid': 'Toggle level grid',
    'settings.shortcut.levelCancel': 'Cancel gesture or clear selection',
    'settings.shortcut.levelNudgeLeft': 'Nudge selection left',
    'settings.shortcut.levelNudgeRight': 'Nudge selection right',
    'settings.shortcut.levelNudgeUp': 'Nudge selection up',
    'settings.shortcut.levelNudgeDown': 'Nudge selection down',
    'settings.shortcut.levelSelectTool': 'Select tool',
    'settings.shortcut.levelMoveTool': 'Move tool',
    'settings.shortcut.levelPaintTool': 'Paint tool',
    'settings.shortcut.levelEraseTool': 'Erase tool',
    'settings.shortcut.levelFillTool': 'Fill tool',
    'settings.shortcut.levelPlaceTool': 'Place tool',
    'settings.shortcut.levelStampTool': 'Stamp tool',
    'settings.shortcut.invalid':
        'Use a supported shortcut, such as mod+s, v, or delete.',
    'settings.shortcut.modifierRequired':
        'Use mod, cmd, or ctrl with this action so it does not intercept text input.',
    'settings.shortcut.conflict': 'Conflicts with {action}.',
    'settings.choose_cli': 'Select ZARVAN CLI',
    'settings.choose_flutter': 'Select Flutter SDK',
    'project_open_screen.empty_title': 'Start with a game project',
    'project_open_screen.empty_help':
        'Create a starter here, or use `zarvan create my_game` in a terminal. To return to an existing project, paste its folder path or browse to it.',
    'project_open_screen.missing_folder': 'Folder not found',
    'project_open_screen.remove_recent': 'Remove from recent projects',
    'documentation.back': 'Back to Studio',
    'documentation.title': 'ZARVAN Documentation',
    'documentation.pages_bundled': '{count} pages bundled',
    'documentation.search': 'Search all documentation',
    'documentation.clear_search': 'Clear search',
    'documentation.load_failed': 'Could not load documentation',
    'documentation.page': 'Documentation page',
    'documentation.no_matches': 'No matching pages',
    'documentation.search_help': 'Try a different word or a package name.',
    'documentation.offline': 'Offline documentation · Markdown',
    'documentation.choose_page': 'Choose a page',
    'documentation.choose_page_help':
        'Select a document from the navigation list.',
    'documentation.copyPath': 'Copy page path',
    'documentation.open_link_failed': 'Could not open this link.',
    'documentation.group.documentation': 'Documentation',
    'documentation.group.guides': 'Guides',
    'documentation.group.studio': 'Studio',
    'documentation.group.tutorials': 'Tutorials',
    'documentation.group.concepts': 'Concepts',
    'documentation.group.reference': 'Reference',
    'documentation.group.packages': 'Packages',
    'documentation.group.core': 'Core',
    'documentation.group.gameplay': 'Gameplay',
    'documentation.group.adr': 'Architecture decisions',
    'documentation.group.examples': 'Examples',
    'documentation.group.proposals': 'Proposals',
    'documentation.group.project': 'Project',
    'documentation.group.persian': 'Persian',
    'documentation.bad_link': 'This documentation link is malformed.',
    'documentation.missing_page': 'This page is not bundled: {path}',
    'documentation.missing_section': 'Section not found: #{id}',
    'project_open_screen.no_update_server_configured':
        'No update server configured',
    'project_open_screen.no_update_server_help':
        'Add the manifest URL and publisher public key in Settings > Updates. The update center stays disabled until both values are saved.',
    'project_open_screen.open_update_settings': 'Open update settings',
    'common.ok': 'OK',
    'common.retry': 'Retry',
    'image_view.that_image_no_longer_exists': 'That image no longer exists.',
    'image_view.image_failed': 'This image could not be shown.',
    'preview_view.profiler': 'Profiler',
    'preview_view.profiler.step': 'Step {ms} ms · {entities} entities',
    'preview_view.profiler.enginePaint': 'Engine paint {ms} ms',
    'preview_view.profiler.paint': 'Paint {ms} ms (avg {average})',
    'preview_view.profiler.empty': 'No systems timed yet.',
    'preview_view.profiler.average': '{ms} avg',
    'preview_view.profiler.max': '{ms} max',
    'preview_view.fit_width': 'Fit width',
    'preview_view.press_play_to_run_the_level': 'Press play to run the level.',
    'preview_view.control.left': 'Left',
    'preview_view.control.jump': 'Jump',
    'preview_view.control.right': 'Right',
    'preview_view.textures': 'Textures',
    'preview_view.textures_none_declared': 'Textures (none declared)',
    'bootstrap_screen.skip': 'Skip',
    'bootstrap_screen.later': 'Later',
    'bootstrap_screen.accept': 'Accept',
    'bootstrap_screen.retry': 'Retry',
    'bootstrap_screen.install_accepted': 'Install accepted',
    'bootstrap_screen.try_again': 'Try again',
    'bootstrap_screen.check_again': 'Check again',
    'bootstrap_screen.updates_and_downloads': 'Updates and downloads',
    'bootstrap_screen.unsignedManifest': 'The release list is not signed.',
    'bootstrap_screen.invalidSignature':
        'The release list signature does not match the publisher key.',
    'bootstrap_screen.checksumMismatch':
        'A download does not match its checksum.',
    'bootstrap_screen.unverifiedManifest':
        'The release list could not be verified.',
    'bootstrap_screen.offline':
        'The release server cannot be reached ({detail}). Existing projects still open using downloaded files.',
    'bootstrap_screen.rejected': 'Nothing was offered. {reason}',
    'bootstrap_screen.empty': 'Nothing to download.',
    'bootstrap_screen.new': 'New',
    'bootstrap_screen.update': 'Update',
    'bootstrap_screen.upToDate': 'Up to date',
    'bootstrap_screen.installedVerified': 'Installed, checksum verified',
    'bootstrap_screen.downloading': 'Downloading {percent}%',
    'bootstrap_screen.failed': 'Failed: {error}',
    'brush_panel.delete_brush': 'Delete brush',
    'brush_panel.no_brushes_yet': 'No brushes yet.',
    'brush_panel.save_as_prefab': 'Save as prefab',
    'brush_panel.new_tile_brush': 'New tile brush',
    'brush_panel.brushes': 'Brushes',
    'brush_panel.brush_name': 'Brush name',
    'brush_panel.example_brush_name': 'e.g. ledge',
    'brush_panel.pattern': 'Pattern',
    'brush_panel.pattern_help':
        '1 1 1\n_ 2 _  (one row per line; _ leaves a cell alone; 0 erases)',
    'brush_panel.select_objects': 'Select one or more objects first.',
    'brush_panel.prefab_name': 'Prefab name',
    'brush_panel.valid_name_help': 'A–Z, 0–9, _ and -',
    'brush_panel.invalid_prefab_name':
        'A prefab name may only use A–Z, 0–9, "_" and "-".',
    'brush_panel.saved_prefab': 'Saved {path}',
    'brush_panel.tile_brush_size': '{width}×{height} tiles',
    'brush_panel.prefab': 'Prefab',
    'diagnostics.empty': 'No diagnostics.',
    'diagnostics.projectCommand': 'Project command',
    'diagnostics.commandTitle': 'command diagnostics',
    'assets.empty': 'No assets yet',
    'assets.total': 'Assets ({count})',
    'assets.section.spriteSheets': 'Sprite sheets',
    'assets.section.images': 'Images',
    'assets.section.audio': 'Audio',
    'assets.section.data': 'Data',
    'assets.section.prefabs': 'Prefabs',
    'assets.atlasSummary': '{count} sprites',
    'assets.atlasUndeclaredSummary': '{count} sprites · not declared',
    'assets.atlasTitle': '{id} — {count} sprites ({image})',
    'diagnostics.buildStepFailed': 'Build step failed.',
    'diagnostics.pipelineFailed': 'The build pipeline failed.',
    'diagnostics.commandExitedCode': 'Command exited with code {code}.',
    'diagnostics.couldNotStartCommand': 'Could not start command: {error}',
    'diagnostics.gradleConfigurationError': 'Gradle build script error',
    'project.couldNotRunPubGet': 'Could not run "{flutter} pub get": {error}',
    'project.creationTimedOut':
        'Project creation timed out after {minutes} minutes.',
    'project.executableNotFound': 'No executable was found.',
    'project.couldNotStartExecutable':
        'Could not start "{executable}": {error}. Install or expose the ZARVAN CLI on PATH, then retry.',
    'project.couldNotStartZarvanCli':
        'Could not start the ZARVAN CLI ({error}). Install the CLI with:\n{command}\n\nThen retry, or set its executable path in Settings > General if it is in a custom location. Configure the Flutter SDK folder there too if Flutter is not on PATH.',
    'diff.noDifferences': 'No differences.',
    'diff.unsavedChanges': 'Unsaved changes',
    'diff.unnamedEntity': '(unnamed {components})',
    'diff.addedEntity': 'Added {name}',
    'diff.removedEntity': 'Removed {name}',
    'diff.addedComponent': '{entity}: added {component} {value}',
    'diff.removedComponent': '{entity}: removed {component}',
    'diff.changedField': '{entity}.{component}.{field}: {before} → {after}',
    'atlas_view.pick_a_sprite': 'Pick a sprite',
    'atlas_view.noAtlases':
        'No atlases are declared. Add them to assets/studio_atlases.json to pick sprites here.',
    'atlas_view.noSprites': 'This atlas has no readable sprites.',
    'atlas_view.readFailed': 'Could not read {path}: {error}',
    'code.formatOnSave': 'Format on save',
    'code.formatUnavailable':
        'Formatting is unavailable because the Dart analyzer is not connected.',
    'code.formatFailed': 'Could not format: {error}',
    'code.analysisFailed': 'Analysis failed: {error}',
    'code.languageRequestFailed':
        'The Dart language server request failed: {error}',
    'code.goToLine': 'Go',
    'code.goToLineDialogTitle': 'Go to Line',
    'code.goToLineHint': 'Line number (1–{count})',
    'code.goToLineRange': 'Enter a line from 1 to {count}.',
    'code.goToLineShortcut': 'Go to line (Cmd/Ctrl+G)',
    'code.undo': 'Undo edit',
    'code.redo': 'Redo edit',
    'code.moreActions': 'More editor actions',
    'code.rename': 'Rename',
    'code.renameTitle': 'Rename symbol',
    'code.renameFileMissing':
        'Rename could not continue because {file} no longer exists.',
    'code.renameFileChanged':
        '{file} has unsaved or external changes. Save or reload it, then retry the rename.',
    'code.renameApplyFailed': 'Could not apply the rename: {error}',
    'code.settings': 'Editor settings',
    'code.analyze': 'Analyze project (compile check)',
    'code.outline': 'Document outline',
    'code.analyzerReady': 'Dart analysis connected',
    'code.analyzerOffline': 'Local editing mode',
    'code.cursorPosition': 'Ln {line}, Col {column}',
    'code.selectedCharacters': '{count} selected',
    'code.plainText': 'Plain text',
    'code.discard': 'Discard',
    'code.discardTitle': 'Discard unsaved changes?',
    'code.replaceAll': 'Replace All',
    'code.replace': 'Replace',
    'code.closeFind': 'Close (Esc)',
    'code.nextMatch': 'Next match (Enter)',
    'code.prevMatch': 'Previous match (Shift+Enter)',
    'code.find': 'Find',
    'common.close': 'Close',
    'common.clear': 'Clear',
    'common.booleanTrue': 'True',
    'common.booleanFalse': 'False',
    'studio.openProjectFailed': 'Could not open project: {error}',
    'code.noProblems': 'No problems in this file.',
    'code.apply': 'Apply',
    'code.applyEditsOthersTitle': 'Apply changes to other files?',
    'code.recoveryAvailable': 'A recoverable draft is available.',
    'code.recoverySaveFailed':
        'Could not save a recovery draft. Check project folder permissions and free space.',
    'code.recoverySaveFailedShort': 'Could not save a recovery draft.',
    'code.saveFailed': 'Could not save: {error}',
    'code.problems': 'Problems',
    'code.referencesPanel': 'References ({count})',
    'code.outlinePanel': 'Outline ({count})',
    'code.quickFixesPanel': 'Quick fixes ({count})',
    'code.hoverPanel': 'Hover',
    'code.nothingToShow': 'Nothing to show here.',
    'code.expandFold': 'Expand',
    'code.collapseFold': 'Collapse',
    'code.noSymbols': 'No symbols found',
    'code.symbolCount': '{count} symbol(s)',
    'common.restore': 'Restore',
    'common.discard': 'Discard',
    'graph.import': 'Import',
    'common.cancel': 'Cancel',
    'common.apply': 'Apply',
    'graph.importHint':
        'path relative to the project, e.g. assets/ai/guard.json',
    'graph.importTitle': 'Import a behavior tree',
    'graph.importReadFailed': '{path} could not be read',
    'graph.importInvalidJson': '{path} is not valid JSON',
    'graph.importInvalidTree': '{path} is not a behavior tree',
    'graph.selectNode': 'Select a node to edit it.',
    'graph.fit': 'Fit all nodes',
    'graph.zoomIn': 'Zoom in',
    'graph.zoomOut': 'Zoom out',
    'graph.zoomPreset': 'Choose zoom level',
    'graph.importTooltip': 'Import a behavior tree JSON',
    'graph.export': 'Export engine JSON to assets/ai/',
    'graph.addNode': 'Add node',
    'graph.save': 'Save',
    'graph.saveFailed': 'Could not save graph: {error}',
    'graph.exportFailed': 'Could not export graph: {error}',
    'graph.undo': 'Undo',
    'graph.redo': 'Redo',
    'graph.deleteNode': 'Delete selected node',
    'graph.openInspector': 'Open Inspector',
    'graph.inspector': 'Inspector',
    'graph.collapseInspector': 'Collapse Inspector',
    'graph.expandInspector': 'Expand Inspector',
    'graph.node': 'Node',
    'graph.entry': 'Entry',
    'graph.setEntry': 'Set as entry',
    'graph.editJson': 'Edit {field} as JSON',
    'graph.editField': 'Edit {field}',
    'graph.json': 'JSON',
    'graph.empty': 'Empty',
    'graph.itemCount': '{count} item(s)',
    'graph.fieldCount': '{count} field(s)',
    'graph.recoveryAvailable': 'A recoverable draft is available.',
    'graph.restore': 'Restore',
    'graph.discard': 'Discard',
    'graph.invalidArray': 'This field needs a JSON array.',
    'graph.invalidObject': 'This field needs a JSON object.',
    'graph.applyFailed': 'Could not apply {field}: {error}',
    'graph.objectKeys': '{field} needs a JSON object with string keys.',
    'graph.recoveryClearFailed': 'Could not clear the graph recovery draft.',
    'graph.recoverySaveFailed':
        'Could not save a graph recovery draft. Check project folder permissions and free space.',
    'graph.recoverySaveFailedShort': 'Could not save a graph recovery draft.',
    'graph.recoveryRestoreFailed': 'Could not restore draft: {error}',
    'level.gameStarted': 'Game started. Its output is in .studio/playtest.log.',
    'graph.exportedTo': 'Exported to {path}',
    'code.references': '{count} reference(s)',
    'code.fixes': '{count} fix(es)',
    'code.fontSize': 'Font size: {size}',
    'code.tabWidth': 'Tab width: {width}',
    'level.startFailed': 'Could not start the game: {error}',
    'level.openFailed': 'Could not open {path}: {error}',
    'level.recoveryReadFailed': 'Could not read autosave recovery: {error}',
    'level.recoveryDiscardFailed': 'Could not discard recovery draft: {error}',
    'level.recoveryTitle': 'Autosaved draft changes',
    'level.addToLevel': 'Add to level',
    'level.addObject': 'Add object',
    'level.objectCount': '{count} objects',
    'level.defaultEntityName': 'Entity {count}',
    'level.sceneGroup.camera': 'Camera',
    'level.sceneGroup.player': 'Player',
    'level.sceneGroup.terrain': 'Terrain',
    'level.sceneGroup.platforms': 'Platforms',
    'level.sceneGroup.enemies': 'Enemies',
    'level.sceneGroup.objects': 'Objects',
    'level.sceneGroup.hide': 'Hide {group}',
    'level.sceneGroup.show': 'Show {group}',
    'level.sceneGroup.showAll': 'Show all {group}',
    'level.sceneGroup.lock': 'Lock {group}',
    'level.sceneGroup.unlock': 'Unlock {group}',
    'level.sceneSearch': 'Find an entity or component',
    'level.sceneNoMatches': 'No scene entries match this search.',
    'level.sceneEmpty': 'No objects in this level yet. Add one to get started.',
    'level.entityVisibility.hide': 'Hide entity',
    'level.entityVisibility.show': 'Show entity',
    'level.entityLock.lock': 'Lock entity',
    'level.entityLock.unlock': 'Unlock entity',
    'level.objects': 'Objects',
    'level.brushes': 'Brushes',
    'level.openProjectUseBrushes': 'Open a project to use brushes.',
    'level.scene': 'Scene',
    'level.assets': 'Assets',
    'level.noAssetsLoaded': 'No assets loaded.',
    'level.loadingAssets': 'Loading project assets…',
    'level.assetIndexFailed': 'Could not index project assets: {error}',
    'level.refreshAssets': 'Refresh project assets',
    'level.openProjectBrowseAssets': 'Open a project to browse assets.',
    'level.noDevices': 'No devices found.',
    'level.playTestOutput': 'Play-test output',
    'level.saveFailed': 'Could not save: {error}',
    'level.levels': 'Levels',
    'level.recoveryAvailable':
        'An autosaved draft differs from this level on disk.',
    'level.compare': 'Compare',
    'level.discardDraft': 'Discard draft',
    'level.restoreDraft': 'Restore draft',
    'level.browseAssets': 'Browse all project assets',
    'level.searchAssets': 'Search assets…',
    'level.clearSearch': 'Clear search',
    'level.previewStart': 'Run preview',
    'level.configuredTriggerEvents': 'Configured trigger events',
    'level.triggerZones': '{count} trigger zones',
    'level.addTriggerZoneHelp':
        'Add a triggerZone component to route a level event.',
    'level.gridSize': 'Grid size',
    'level.grid': 'Grid',
    'level.moreActions': 'More level actions',
    'level.diagnosticsCount': 'Diagnostics ({count})',
    'level.deviceNamed': 'Device: {device}',
    'level.hideProjectFiles': 'Hide project files',
    'level.lockedBy':
        '{owner} is editing this level (since {time}). Saving is off so you do not overwrite their work.',
    'level.noImageAssets': 'No image assets',
    'level.noMatchingAssets': 'No matching assets',
    'level.console': 'Console',
    'level.events': 'Events',
    'level.preview': 'Preview',
    'level.pausePreview': 'Pause preview',
    'level.resumePreview': 'Resume preview',
    'level.consoleReady': 'Ready. Select an object or run a preview.',
    'level.unnamedTrigger': 'Unnamed trigger',
    'level.noPayload': 'No payload',
    'level.openBrushes': 'Open tile and prefab brushes',
    'level.starting': 'Starting…',
    'level.stopping': 'Stopping…',
    'level.retryGame': 'Retry game',
    'level.readOnly': 'Read only',
    'level.disableSnap': 'Disable snap',
    'level.enableSnap': 'Enable snap',
    'level.hideTiles': 'Hide tiles',
    'level.hideEntities': 'Hide entities',
    'level.ambiguousRecovery':
        'An older autosave shares its filename with another level. It was kept in .studio/autosave and was not restored automatically.',
    'level.entityNumber': 'Entity {number}',
    'level.projectFallback': 'Project',
    'level.tileId': 'Tile',
    'level.tileIdTooltip': 'Active tile ID for Paint Tile and Fill',
    'graph.loadFailed': 'Could not read graph file: {error}',
    'code.loadFailed': 'Could not read file: {error}',
    'database.conflictBanner':
        'This database changed on disk outside Studio. Reload to pick up external edits or overwrite with your current changes.',
    'database.reloadFromDisk': 'Reload from disk',
    'database.overwriteDisk': 'Overwrite disk',
    'level.selectionActive': '{count} selected · active: {name}',
    'level.selectionOne': 'Selected: {name}',
    'level.hint.select':
        'Select · drag empty space to select a region; drag objects to move; drag sprite handles to resize; Shift-click adds to the selection.',
    'level.hint.move':
        'Move · drag an entity from any point; Snap controls its landing position.',
    'level.hint.paint':
        'Paint · click or drag tiles; each stroke is one undo step.',
    'level.hint.erase': 'Erase · click or drag tiles to clear them.',
    'level.hint.fill': 'Fill · click a connected tile region to fill it.',
    'level.hint.place':
        'Place · click the canvas to add the selected palette entity.',
    'level.chooseBrushFirst':
        'Choose a tile pattern or prefab in the palette first.',
    'level.hint.stamp': 'Stamp · click the canvas to place {name}.',
    'level.tool.select': 'Select',
    'level.tool.move': 'Move',
    'level.tool.paintTile': 'Paint',
    'level.tool.eraseTile': 'Erase',
    'level.tool.fill': 'Fill',
    'level.tool.placeEntity': 'Place',
    'level.tool.stamp': 'Stamp',
    'level.tool.selectHelp':
        'Select ({shortcut}) · {selectAll} selects visible unlocked objects · drag empty space to select or Shift-drag to add · {cancel} cancels or clears',
    'level.noShortcut': 'no shortcut',
    'level.canvasPanSemantics':
        'Level canvas: drag to pan, pinch or use zoom controls to change scale',
    'level.canvasEditSemantics':
        'Level canvas: use the selected tool; drag empty space to select a region; Shift-click or Shift-drag empty space to add objects; enable Pan to move the view',
    'level.undoTooltip': 'Undo ({shortcut}){label}',
    'level.redoTooltip': 'Redo ({shortcut}){label}',
    'level.playTestDiagnosticTitle': 'Play-test diagnostics',
    'level.duplicateSelection': 'Duplicate selected ({shortcut})',
    'level.deleteSelection': 'Delete selected ({shortcut})',
    'assetViewer.fileType': 'ZARVAN asset archive',
    'assetViewer.title': 'ZARVAN Asset Viewer',
    'assetViewer.openArchive': 'Open archive',
    'assetViewer.welcomeTitle': 'Inspect a ZARVAN asset pack',
    'assetViewer.welcomeBody':
        'Browse its contents, preview images and text, and verify entry hashes.',
    'assetViewer.chooseFile': 'Choose .zarvanasset file',
    'assetViewer.filterEntries': 'Filter entries',
    'assetViewer.noMatches': 'No matching entries',
    'assetViewer.noMatchesHelp': 'Try another search or clear the filter.',
    'assetViewer.entryCount': '{count} entries',
    'assetViewer.emptyTitle': 'The archive is empty',
    'assetViewer.emptyBody': 'This archive does not contain any entries.',
    'assetViewer.readEntryFailed': 'Could not read entry:\n{error}',
    'assetViewer.moreBytes': '… ({count} more bytes)',
    'assetViewer.archive': 'Archive',
    'assetViewer.format': 'Format',
    'assetViewer.archiveSize': 'Archive size',
    'assetViewer.entries': 'Entries',
    'assetViewer.selectedEntry': 'Selected entry',
    'assetViewer.selectAssetHelp': 'Select an asset to see its metadata.',
    'assetViewer.storedSize': 'Stored size',
    'assetViewer.originalSize': 'Original size',
    'assetViewer.compression': 'Compression',
    'assetViewer.payloadOffset': 'Payload offset',
    'assetViewer.croppedRegions': 'Cropped atlas regions',
    'assetViewer.integrityVerified': 'Integrity verified',
    'assetViewer.verificationPending': 'Verification pending',
    'assetViewer.closeCropPreview': 'Close cropped image preview',
    'assetViewer.imagePreviewFailed': 'Image preview failed: {error}',
    'assetViewer.openCrop': 'Open cropped image {name}',
    'assetViewer.croppedRegionsCount': 'Cropped atlas regions ({count})',
    'assetViewer.atlasDecodeFailed': 'Could not decode atlas: {error}',
    'assetViewer.closePreview': 'Close preview',
    'assetViewer.imageDecodeFailed': 'Could not decode image: {error}',
    'database.status.openToBegin': 'Open a database snapshot to begin',
    'database.discardUnsavedTitle': 'Discard unsaved database edits?',
    'database.discardUnsavedBody':
        '{action} will discard changes that have not been saved.',
    'database.discardDraftTitle': 'Discard unapplied document edits?',
    'database.discardDraftBody':
        '{action} will discard the current JSON draft. Changes already applied to the database will remain unsaved.',
    'database.replaceFileTitle': 'Replace existing file?',
    'database.replaceFileBody': '{path} already exists. Replace its contents?',
    'database.replaceFile': 'Replace file',
    'database.action.leave': 'Leaving the Database Editor',
    'database.action.openAnother': 'Opening another database',
    'database.action.create': 'Creating a new database',
    'database.action.selectDocument': 'Selecting another document',
    'database.action.createDocument': 'Creating another document',
    'database.action.createCollection': 'Creating a collection',
    'database.action.deleteCollection': 'Deleting this collection',
    'database.action.deleteDocument': 'Deleting this document',
    'database.action.switchCollection': 'Switching collections',
    'database.status.chooseFile': 'Choose a database file…',
    'database.fileType': 'ZARVAN database',
    'database.status.cancelled': 'Open cancelled',
    'database.error.rootObject': 'The database root must be a JSON object.',
    'database.error.unsupportedFormat':
        'Unsupported JSON database. Expected a ZARVAN snapshot or a quiz database with schemaVersion, categories, and questions.',
    'database.status.loaded': 'Loaded {path}',
    'database.error.open': 'Could not open database',
    'database.error.openDetails': 'Could not open database: {error}',
    'database.applyBeforeSave':
        'Apply the current document edits before saving the database.',
    'database.error.externalChange':
        'This database changed outside Studio. Reopen it before saving to protect the newer file.',
    'database.status.saveBlocked': 'Changed on disk · save blocked',
    'database.status.savedWithEdits': 'Saved {path} · newer edits remain',
    'database.status.saved': 'Saved {path}',
    'database.error.save': 'Could not save database: {error}',
    'database.status.newDatabase': 'New database',
    'database.error.documentObject': 'A document must be a JSON object.',
    'database.error.documentId': 'Document must have a non-empty string id.',
    'database.error.documentInternalId':
        'Document must have a non-empty string _id.',
    'database.error.duplicateId': 'That _id already exists in this collection.',
    'database.documentApplied':
        'Document applied. Save the database to write the file.',
    'database.error.invalidDocument': 'Invalid document: {error}',
    'database.status.newDocumentDraft': 'New document edits not applied',
    'database.createCollection': 'Create collection',
    'database.collectionName': 'Collection name',
    'database.status.collectionCreated': 'Collection {name} created',
    'database.confirmDeleteCollection': 'Delete "{name}"?',
    'database.deleteCollectionBody':
        'This removes {count} documents from the open snapshot.',
    'database.deleteCollection': 'Delete collection',
    'database.workspaceSubtitle': 'Document database workspace',
    'database.new': 'New',
    'database.open': 'Open',
    'database.saveShortcut': 'Save ({shortcut})',
    'database.saving': 'Saving…',
    'database.saveDirty': 'Save *',
    'database.save': 'Save',
    'database.summaryCounts':
        '{collections} collections · {documents} documents',
    'database.welcomeTitle': 'Open a database snapshot',
    'database.welcomeBody':
        'Load a ZARVAN JSON snapshot to browse collections, edit documents, and save changes.',
    'database.filePath': 'Database file path',
    'database.openDatabase': 'Open database',
    'database.collections': 'Collections',
    'database.documentCount': '{count} documents',
    'database.collectionActions': 'Collection actions',
    'database.searchDocuments': 'Search documents',
    'database.field': 'Field',
    'database.anyField': 'Any field',
    'database.exactValue': 'Exact value',
    'database.exampleValue': 'e.g. birds',
    'database.documents': 'Documents',
    'database.results': '{count} results',
    'database.newDocument': 'New document',
    'database.noDocumentMatches': 'No documents match this query',
    'database.pageRange': '{start}–{end} of {count}',
    'database.previousPage': 'Previous page',
    'database.nextPage': 'Next page',
    'database.unsavedDocument': 'Unsaved document',
    'database.fieldCountAndCollection': '{count} fields · {collection}',
    'database.json': 'JSON',
    'database.fields': 'Fields',
    'database.deleteDocument': 'Delete document',
    'database.apply': 'Apply',
    'database.status.draftDirty': 'Document edits not applied',
    'database.selectOrCreate': 'Select a document or create one.',
    'database.fixJsonForFields': 'Fix the JSON before viewing fields.',
    'database.noFields': 'No fields yet.',
    'database.value.null': 'null',
    'database.value.array': 'array',
    'database.value.object': 'object',
    'level.showProjectFiles': 'Show project files',
    'atlas_view.sprites': '{id}  ({count} sprites)',
    'level.title': 'Level',
    'level.reloaded': 'Reloaded: someone saved a newer version of this level.',
    'level.changedOnDisk':
        'This level was changed on disk while you have unsaved edits.',
    'level.reloadMine': 'Reload (discard my edits)',
    'level.keepMine': 'Keep my edits',
    'level.changes': 'Show unsaved changes',
    'level.stopGame': 'Stop the running game',
    'level.device': 'Run on',
    'level.runPreview': 'Run the level in the preview',
    'level.runGame': 'Run the game on this level (a separate process)',
    'level.save': 'Save (Cmd/Ctrl+S)',
    'level.showGrid': 'Show grid',
    'level.snapGrid': 'Snap to grid',
    'level.showTiles': 'Show tiles',
    'level.showEntities': 'Show entities',
    'level.deleteSelected': 'Delete selected entity',
    'level.takeOver': 'Take over',
    'level.modeEdit': 'Edit',
    'level.modePreview': 'Preview',
    'level.canvasPan': 'Pan canvas',
    'level.pan': 'Pan',
    'level.zoomIn': 'Zoom in',
    'level.zoomOut': 'Zoom out',
    'level.zoomPreset': 'Choose zoom level',
    'level.zoomScrollHint': 'Scroll to zoom around the pointer',
    'level.fitCanvas': 'Fit canvas',
    'level.palette': 'Palette',
    'level.inspector': 'Inspector',
    'level.collapsePanel': 'Collapse panel',
    'level.expandPanel': 'Expand panel',
    'palette.search': 'Find a component',
    'palette.empty': 'Empty entity',
    'inspector.none': 'Select an entity to edit its properties.',
    'inspector.pickSprite': 'Pick sprite',
    'inspector.noSprite': 'Choose a sprite',
    'inspector.component.transform': 'Transform',
    'inspector.component.collision': 'Collision',
    'inspector.selectionSummary':
        '{count} selected. Entity fields edit the active object; Layer affects all.',
    'inspector.entityName': 'Entity name',
    'inspector.unnamedEntity': 'Unnamed entity',
    'inspector.visible': 'Visible',
    'inspector.locked': 'Locked',
    'inspector.layer.label': 'Layer',
    'inspector.layer.mixed': 'Mixed draw order',
    'inspector.layer.custom': 'Custom · {value}',
    'inspector.layer.background': 'Background · -100',
    'inspector.layer.world': 'World · 0',
    'inspector.layer.foreground': 'Foreground · 100',
    'inspector.layer.none': 'No render layer',
    'inspector.editStructured': 'Edit {summary}',
    'inspector.itemCount': '{count} items',
    'inspector.keyCount': '{count} keys',
    'inspector.itemsRange': '{min}–{max} items allowed',
    'inspector.itemsMinimum': 'At least {count} items',
    'inspector.itemsMaximum': 'At most {count} items',
    'inspector.valueRange': 'Allowed range: {min}–{max}',
    'inspector.valueMinimum': 'Minimum: {value}',
    'inspector.valueMaximum': 'Maximum: {value}',
    'inspector.json': 'JSON',
    'inspector.noSchema':
        'No schema for this component, so it is shown read-only.',
    'inspector.emptyPropertyName': 'Property names cannot be empty.',
    'inspector.duplicateProperty': 'Property "{name}" is repeated.',
    'inspector.propertyError': 'Property "{name}": {error}',
    'inspector.itemError': 'Item {index}: {error}',
    'inspector.mustWholeNumber': '{name} must be a whole number.',
    'inspector.mustBeNumber': '{name} must be a number.',
    'inspector.mustBeVector2': '{name} must contain two numbers, like "3, 4".',
    'inspector.editFieldTitle': 'Edit {component}.{field}',
    'inspector.structuredCount':
        '{count} {kind} · nested fields use their declared schema',
    'inspector.propertyCountLabel': 'properties',
    'inspector.itemCountLabel': 'items',
    'inspector.addProperty': 'Add property',
    'inspector.addItem': 'Add item',
    'inspector.noItems': 'No items yet. Add an item to begin.',
    'inspector.moveItemUp': 'Move item up',
    'inspector.moveItemDown': 'Move item down',
    'inspector.itemIndex': 'Item {index}',
    'inspector.removeItem': 'Remove item {index}',
    'inspector.noProperties': 'No properties yet. Add a property to begin.',
    'inspector.property': 'Property',
    'inspector.removeProperty': 'Remove property {name}',
    'inspector.kind.null': 'Null',
    'inspector.kind.boolean': 'Boolean',
    'inspector.kind.number': 'Number',
    'inspector.kind.string': 'String',
    'inspector.kind.list': 'List',
    'inspector.kind.object': 'Object',
    'inspector.setValue': 'Set value',
    'inspector.nullValue': 'Null',
    'inspector.unsetValue': 'Not set',
    'inspector.setOptionalValue': 'Set optional value',
    'inspector.clearOptionalValue': 'Clear optional value',
    'inspector.jsonLabel': '{label} · JSON',
    'inspector.editItemCount': 'Edit {count} items',
    'inspector.editFieldCount': 'Edit {count} fields',
    'inspector.fixStructure': 'Fix structure',
    'inspector.editStructure': 'Edit structure',
    'inspector.valueMustBeNumber': 'Value must be a number.',
    'inspector.valueMustBeJsonList': 'Value must be a JSON list.',
    'inspector.valueMustBeJsonObject': 'Value must be a JSON object.',
    'clip.title': 'Animation clip',
    'clip.recoveryAvailable': 'A recoverable draft is available.',
    'clip.recoverySaveFailed':
        'Could not save a recovery draft. Check project folder permissions and free space.',
    'clip.recoverySaveFailedShort': 'Could not save a recovery draft.',
    'clip.recoveryRestoreFailed': 'Could not restore draft: {error}',
    'clip.removeEvent': 'Remove event',
    'clip.unsaved': 'Unsaved',
    'clip.save': 'Save (Cmd/Ctrl+S)',
    'clip.saveFailed': 'Could not save clip: {error}',
    'clip.undo': 'Undo ({shortcut})',
    'clip.redo': 'Redo ({shortcut})',
    'clip.empty': 'No clips in this file.',
    'clip.duration': 'Frame duration (s)',
    'clip.loop': 'Loop',
    'clip.frames': 'Frames',
    'clip.regionName': 'Region name',
    'clip.addFrame': 'Add frame',
    'clip.removeFrame': 'Remove frame',
    'clip.pivot': 'Pivot (atlas pixels)',
    'clip.applyPivot': 'Apply pivot',
    'clip.events': 'Frame events',
    'clip.eventType': 'Type',
    'clip.eventData': 'Data JSON',
    'clip.addEvent': 'Add event',
    'clip.badDuration': 'Frame duration must be a positive number.',
    'clip.badPivot': 'Pivot X/Y must be numbers.',
    'clip.badEventData': 'Event data must be a JSON object.',
    'clip.preview': 'Preview',
    'clip.previewPickAtlas':
        'Pick an atlas region to preview this clip against a sheet.',
    'clip.previewEmpty': 'Add frames to preview the clip.',
    'clip.previewMissingAtlas':
        'Atlas "{id}" is not in studio_atlases.json or failed to load.',
    'clip.pickRegion': 'Pick region from atlas',
    'clip.replaceRegion': 'Replace selected frame region',
    'clip.pickAtlas': 'Choose atlas for preview',
    'clip.onionSkin': 'Onion-skin neighbors',
    'clip.play': 'Play',
    'clip.pause': 'Pause',
    'clip.atlasLabel': 'Atlas: {id}',
    'clip.timeline': 'Timeline',
    'clip.timelineAddHint':
        'Tap to add the draft event type/data to this frame',
    'clip.enginePlaytest':
        'EngineView playtest (AnimationSystem + real pivots/events)',
    'clip.playtestRestart': 'Restart playtest from frame 0',
  };

  static bool _registered = false;

  static final LocalizationManager _manager = LocalizationManager.instance;

  static void _registerEnglish() {
    if (_registered) return;
    _registered = true;
    _manager.setFallbackLocale('en');
    for (final e in english.entries) {
      _manager.addResource(
        LocalizedString(key: e.key, translations: {'en': e.value}),
      );
    }
  }

  /// The text for [key] in the active language, falling back to English, then to
  /// [key] itself for a key the studio does not know.
  static String t(String key, [Map<String, dynamic>? args]) {
    _registerEnglish();
    return _manager.tr(key, args: args);
  }

  /// Synchronously activates a locale from a user-provided catalog, if available.
  /// Use [useAsync] to also load the package's bundled catalog.
  static void use(String locale, {Directory? localesDir}) {
    _registerEnglish();
    if (locale != 'en' && localesDir != null) {
      final file = File(p.join(localesDir.path, '$locale.json'));
      try {
        if (file.existsSync()) {
          final json = jsonDecode(file.readAsStringSync());
          if (json is Map) {
            for (final e in json.entries) {
              final key = e.key as String;
              final value = e.value;
              if (value is! String || !english.containsKey(key)) continue;
              _manager.addResource(
                LocalizedString(
                  key: key,
                  translations: {'en': english[key]!, locale: value},
                ),
              );
            }
          }
        }
      } on Object {
        // A broken translation file leaves English in place.
      }
    }
    _manager.setLocale(locale);
  }

  /// Activates a locale using bundled translations first and user translations
  /// second. User files override bundled entries while omitted keys keep the
  /// package's translations, then fall back to English.
  static Future<void> useAsync(String locale, {Directory? localesDir}) async {
    _registerEnglish();
    if (locale != 'en') {
      String? bundledContents;
      for (final assetPath in [
        'packages/zarvan_studio/locales/$locale.json',
        'locales/$locale.json',
      ]) {
        try {
          bundledContents = await rootBundle.loadString(assetPath);
          break;
        } on Object {
          // A package can be either an app root or a dependency in the host.
        }
      }
      try {
        if (bundledContents != null) {
          _installTranslations(locale, jsonDecode(bundledContents));
        }
      } on Object {
        // A locale without a bundled catalog can still use a user-provided one.
      }

      if (localesDir != null) {
        final file = File(p.join(localesDir.path, '$locale.json'));
        try {
          if (await file.exists()) {
            _installTranslations(locale, jsonDecode(await file.readAsString()));
          }
        } on Object {
          // A broken user catalog leaves the bundled translations in place.
        }
      }
    }
    _manager.setLocale(locale);
  }

  static void _installTranslations(String locale, dynamic json) {
    if (json is! Map) return;
    for (final e in json.entries) {
      final key = e.key;
      final value = e.value;
      if (key is! String || value is! String || !english.containsKey(key)) {
        continue;
      }
      _manager.addResource(
        LocalizedString(
          key: key,
          translations: {'en': english[key]!, locale: value},
        ),
      );
    }
  }

  /// Whether the active language is written right to left.
  static bool get isRtl => _manager.isRTL;
}

/// Where the user's translation files live, next to the studio prefs.
Directory studioLocalesDir({Map<String, String>? env}) {
  final e = env ?? Platform.environment;
  final home = e['HOME'] ?? e['USERPROFILE'] ?? '.';
  return Directory(p.join(home, '.zarvan', 'locales'));
}
