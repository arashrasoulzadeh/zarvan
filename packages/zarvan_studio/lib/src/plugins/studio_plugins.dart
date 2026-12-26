import 'package:zarvan_core/zarvan_core.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';
import 'package:zarvan_core/schemas.dart' show allComponentSchemas;
import 'package:zarvan_flutter/zarvan_flutter.dart'
    show
        Camera,
        CameraRig,
        DayNightCycle,
        InputController,
        ShaderPostFx,
        ViewportConfig;

/// What a field editor is given: which field of which component it edits, its current value, and the
/// function that writes a new value (through the studio's normal, undoable, schema-checked edit path).
class FieldEditorContext {
  const FieldEditorContext({
    required this.component,
    required this.field,
    required this.value,
    this.hasStoredValue = false,
    this.projectRoot,
    this.atlasRegions = const {},
    required this.set,
  });

  final String component;
  final FieldSchema field;
  final Object? value;

  /// Whether the component JSON contains this field's key, including when its
  /// stored value is `null`. Use this with [value] for optional fields, where
  /// an omitted key and explicit `null` have different meanings.
  final bool hasStoredValue;

  /// Project root directory when the inspector is editing a level inside a
  /// project, enabling project-aware asset or file pickers in custom editors.
  final String? projectRoot;

  /// Scanned sprite region names keyed by atlas id for the open project.
  final Map<String, List<String>> atlasRegions;

  /// Applies [value] to the field. A value the schema rejects is refused and shown as the field's error.
  final void Function(Object? value) set;
}

/// Builds a custom control for one component field in the inspector (a colour picker for an ARGB int, a
/// curve editor for a list of points, ...).
typedef FieldEditorBuilder = Widget Function(
  BuildContext context,
  FieldEditorContext editing,
);

/// Values a package page needs while it is open inside a Studio project.
void _ignorePageDirtyState(bool _) {}

class StudioProjectPageContext {
  const StudioProjectPageContext({
    required this.packageName,
    this.pageId = '',
    required this.projectRoot,
    required this.projectManifestChanges,
    required this.openDocument,
    required this.openTerminalCommand,
    required this.openProblems,
    required this.saveRequests,
    this.onDirtyChanged = _ignorePageDirtyState,
  });

  /// Pub package that owns the active page.
  final String packageName;

  /// Stable identifier of the package-owned project page.
  final String pageId;
  final String projectRoot;

  /// Increments when `pubspec.yaml` is saved in Studio or changed on disk.
  /// Package pages can listen to refresh dependency-specific setup UI.
  final ValueListenable<int> projectManifestChanges;

  final ValueChanged<String> openDocument;
  final ValueChanged<String> openTerminalCommand;
  final VoidCallback openProblems;

  /// Increments when Studio's configured Save shortcut is pressed on this page.
  /// The page owns the save operation and should listen while it is mounted.
  final ValueListenable<int> saveRequests;

  /// Reports whether the package page has edits that have not been saved.
  /// Studio uses this state to protect page switches and project exit.
  final ValueChanged<bool> onDirtyChanged;
}

/// Builds a package-owned page in the open-project workspace.
typedef StudioProjectPageBuilder = Widget Function(
  BuildContext context,
  StudioProjectPageContext project,
);

/// Builds a package-owned page label from the active Studio context.
typedef StudioProjectPageLabelBuilder = String Function(BuildContext context);

/// Builds an optional package-owned page description from Studio context.
typedef StudioProjectPageDescriptionBuilder = String? Function(
  BuildContext context,
);

/// An optional page contributed by a package to the open-project workspace.
class StudioProjectPage {
  const StudioProjectPage({
    required this.id,
    required this.title,
    required this.icon,
    required this.builder,
    this.ownerPackage,
    this.description,
    this.titleBuilder,
    this.descriptionBuilder,
    this.isAvailable,
    this.showWhenDependencyMissing = false,
  });

  /// Stable page identifier, unique within the contributing plugin.
  final String id;
  final String title;
  final String? description;

  /// Optional localized title. The static [title] remains the fallback.
  final StudioProjectPageLabelBuilder? titleBuilder;

  /// Optional localized description. The static [description] remains fallback.
  final StudioProjectPageDescriptionBuilder? descriptionBuilder;

  final IconData icon;
  final StudioProjectPageBuilder builder;

  /// Pub package that owns this page. Studio uses it to group the page and to
  /// match the Engine shortcut to a declared dependency. Defaults to the
  /// registering plugin's name when one plugin represents one package.
  final String? ownerPackage;

  /// Return false when this package page does not apply to `projectRoot`.
  /// If this callback throws, Studio reports the error and hides this page.
  final bool Function(String projectRoot)? isAvailable;

  /// Whether to show this page when [ownerPackage] is not declared by the
  /// project. Use this for setup pages that help users add the dependency.
  /// Availability remains limited by [isAvailable], when provided.
  final bool showWhenDependencyMissing;

  /// Returns the page title for the current host locale.
  String titleFor(BuildContext context) => titleBuilder?.call(context) ?? title;

  /// Returns the page description for the current host locale.
  String? descriptionFor(BuildContext context) =>
      descriptionBuilder?.call(context) ?? description;
}

/// One page paired with its owning plugin name.
typedef RegisteredStudioProjectPage = ({
  String pluginName,
  StudioProjectPage page,
});

/// The package name used to group and expose a registered project page.
extension RegisteredStudioProjectPageOwner on RegisteredStudioProjectPage {
  String get ownerPackage => page.ownerPackage ?? pluginName;
}

/// When a plugin's preview setup callback runs relative to level loading and
/// the built-in platformer system pack.
enum PreviewSetupStage {
  /// Register custom component types before level JSON is loaded.
  beforeLevelLoad,

  /// Add game systems that must run before the built-in platformer systems.
  beforePlatformerSystems,

  /// Add game systems that must run after the built-in platformer systems.
  afterPlatformerSystems,
}

/// The engine objects available to a plugin while building the in-Studio preview.
class PreviewSetupContext {
  const PreviewSetupContext({
    required this.world,
    required this.stage,
    required this.namedEntities,
    this.runtime,
  });

  final World world;
  final PreviewSetupStage stage;

  /// Empty before the level loads; afterward maps level entity names to ids.
  final Map<String, EntityId> namedEntities;

  /// Runtime view hooks the host can configure after the level has loaded.
  /// Null only for a context constructed manually outside the Studio preview.
  final PreviewRuntimeSettings? runtime;
}

/// A labeled action button shown in the Studio Preview's on-screen controls.
/// Use the same action id that the game's input controller and systems read.
class PreviewInputControl {
  const PreviewInputControl({
    required this.action,
    required this.label,
    this.icon,
  });

  final String action;
  final String label;
  final IconData? icon;
}

/// Game-specific behavior used by the Studio's runtime preview.
///
/// A host can use the `afterPlatformerSystems` stage to provide the same scene
/// camera, follow target, viewport, day/night lighting, and pointer handlers,
/// attach its per-tick scene hook, and pass the same input bindings and camera
/// shake intensity as its game.
class PreviewRuntimeSettings {
  /// Whether Studio Preview installs the built-in platformer system pack after
  /// [PreviewSetupStage.beforePlatformerSystems]. Set to `false` in a
  /// `beforePlatformerSystems` callback for non-platformer genres (strategy,
  /// idle, factory puzzle, top-down) that supply their own system pack.
  bool installDefaultPlatformerSystems = true;

  /// Optional game key bindings and action state for the preview. Its state is
  /// attached to [inputEntity], or to the default `player` entity when null.
  InputController? inputController;

  /// Optional touch-style action buttons for the preview. Null keeps the
  /// built-in Left/Jump/Right controls; an empty list hides them.
  List<PreviewInputControl>? inputControls;

  /// Entity that receives [inputController]'s action state; defaults to `player`.
  EntityId? inputEntity;

  Camera? camera;
  EntityId? cameraFollowEntity;
  CameraRig? cameraRig;
  ViewportConfig? viewportConfig;

  /// Multiplier for camera shakes; `0` disables them and `1` keeps full strength.
  double? screenShakeIntensity;
  ValueListenable<ShaderPostFx>? postFx;
  Color? backgroundColor;
  double? ambientBrightness;
  DayNightCycle? dayNightCycle;
  bool showAutoTileBitmask = false;
  bool? autoGpuShadows;
  String? colorblindMode;
  void Function(double dt, World world)? onPostTick;
  void Function(Offset worldPosition)? onWorldTap;
  void Function(Offset worldPosition)? onWorldPointerDown;
  void Function(Offset worldStart, Offset worldDelta, bool ended)? onWorldDrag;
}

/// Configures one stage of the in-Studio preview. Register components before
/// loading the level and add ordered systems before or after the platformer pack.
typedef PreviewSetup = void Function(PreviewSetupContext context);

/// An extension registered by a Studio host for game-specific editor behavior.
///
/// Component schemas are shared by the level palette, inspector and validators.
/// Node kinds added here appear in the graph editor's "add node" menu and are checked
/// by the graph validator. They are for **editing and validating**: compiling a graph
/// to engine JSON only knows the built-in kinds, so the host game must also understand
/// any custom node it saves.
class StudioPlugin {
  const StudioPlugin({
    required this.name,
    this.componentSchemas = const {},
    this.fieldSchemas = const {},
    this.nodeKinds = const {},
    this.fieldEditors = const {},
    this.projectPages = const [],
    this.previewSetup,
    this.variableHooks,
  });

  final String name;

  /// Schemas for custom components, used by the palette, inspector and validators.
  final Map<String, ComponentSchema> componentSchemas;

  /// Overrides individual built-in or plugin fields, keyed by
  /// `'<component>.<field>'` (for example `'triggerZone.data'`). This lets a
  /// game package describe its payload without copying the full component schema.
  final Map<String, FieldSchema> fieldSchemas;

  /// New node kinds per graph type.
  final Map<GraphType, Map<String, NodeKind>> nodeKinds;

  /// Custom controls keyed by `'<component>.<field>'` (for example `'sprite.tint'`).
  final Map<String, FieldEditorBuilder> fieldEditors;

  /// Optional project-specific pages owned and built by this package.
  final List<StudioProjectPage> projectPages;

  /// Optional setup for custom component registration and systems in Studio Preview.
  final PreviewSetup? previewSetup;

  /// Registers trusted variable hook factories for editing and preview.
  final void Function(VariableHookRegistry registry)? variableHooks;
}

/// The registered [StudioPlugin]s. Register at startup, before the first screen is built; a later plugin
/// wins when two provide the same kind or field.
class StudioPlugins {
  StudioPlugins._();

  static final List<StudioPlugin> _plugins = [];

  /// The registered plugins, oldest first.
  static List<StudioPlugin> get all => List.unmodifiable(_plugins);

  /// Creates the hook registry used by the variable editor and preview worlds.
  static VariableHookRegistry createVariableHookRegistry() {
    final registry = VariableHookRegistry();
    for (final plugin in _plugins) {
      plugin.variableHooks?.call(registry);
    }
    return registry;
  }

  /// Package pages in registration order, paired with their plugin names.
  static List<RegisteredStudioProjectPage> get projectPages => [
    for (final plugin in _plugins)
      for (final page in plugin.projectPages)
        (pluginName: plugin.name, page: page),
  ];

  /// Adds [plugin]. Registering a second plugin with the same name replaces the first.
  static void register(StudioPlugin plugin) {
    if (plugin.name.trim().isEmpty) {
      throw ArgumentError.value(
        plugin.name,
        'plugin.name',
        'Must not be empty.',
      );
    }
    final pageIds = <String>{};
    for (final page in plugin.projectPages) {
      if (page.id.trim().isEmpty) {
        throw ArgumentError.value(
          page.id,
          'projectPage.id',
          'Must not be empty.',
        );
      }
      if (!pageIds.add(page.id)) {
        throw ArgumentError.value(
          page.id,
          'projectPage.id',
          'Must be unique within plugin ${plugin.name}.',
        );
      }
      if (page.ownerPackage != null && page.ownerPackage!.trim().isEmpty) {
        throw ArgumentError.value(
          page.ownerPackage,
          'projectPage.ownerPackage',
          'Must not be empty when provided.',
        );
      }
    }
    final candidatePlugins = [
      ..._plugins.where((p) => p.name != plugin.name),
      plugin,
    ];
    // Validate field schema overrides eagerly at registration time so invalid
    // plugin declarations fail fast instead of throwing during UI build.
    _buildSchemas(candidatePlugins);
    _plugins.removeWhere((p) => p.name == plugin.name);
    _plugins.add(plugin);
  }

  /// Removes the plugin called [name], if present.
  static void unregister(String name) =>
      _plugins.removeWhere((p) => p.name == name);

  /// Removes every plugin (for tests).
  static void clear() => _plugins.clear();

  /// The node kinds plugins add to graphs of [type].
  static Map<String, NodeKind> nodeKindsFor(GraphType type) => {
    for (final p in _plugins) ...?p.nodeKinds[type],
  };

  /// Built-in schemas merged with plugin schemas; later plugins can replace a
  /// component or override one of its fields by name.
  static Map<String, ComponentSchema> get schemas => _buildSchemas(_plugins);

  static Map<String, ComponentSchema> _buildSchemas(
    Iterable<StudioPlugin> plugins,
  ) {
    final schemas = <String, ComponentSchema>{...allComponentSchemas};
    for (final plugin in plugins) {
      schemas.addAll(plugin.componentSchemas);
      for (final entry in plugin.fieldSchemas.entries) {
        _overrideFieldSchema(schemas, entry.key, entry.value);
      }
    }
    return schemas;
  }

  static void _overrideFieldSchema(
    Map<String, ComponentSchema> schemas,
    String path,
    FieldSchema replacement,
  ) {
    final parts = path.split('.');
    if (parts.length != 2 || parts.any((part) => part.isEmpty)) {
      throw ArgumentError.value(
        path,
        'fieldSchemas key',
        'Expected a component and field separated by one dot.',
      );
    }
    final component = schemas[parts[0]];
    if (component == null) {
      throw ArgumentError.value(
        parts[0],
        'component',
        'Register its component schema before overriding a field.',
      );
    }
    if (replacement.name != parts[1]) {
      throw ArgumentError.value(
        replacement.name,
        'replacement.name',
        'Must match the field name in "$path".',
      );
    }
    if (component.fieldNamed(parts[1]) == null) {
      throw ArgumentError.value(
        path,
        'fieldSchemas key',
        'The component schema has no field with this name.',
      );
    }
    final fields = [
      for (final field in component.fields)
        if (field.name == parts[1]) replacement else field,
    ];
    schemas[parts[0]] = ComponentSchema(component.name, fields);
  }

  /// Gives each plugin a chance to configure the preview at `context.stage`.
  static void configurePreview(PreviewSetupContext context) {
    for (final plugin in _plugins) {
      plugin.previewSetup?.call(context);
    }
  }

  /// The custom control for `'<component>.<field>'`, or null for the default one.
  static FieldEditorBuilder? fieldEditorFor(String component, String field) {
    FieldEditorBuilder? found;
    for (final p in _plugins) {
      found = p.fieldEditors['$component.$field'] ?? found;
    }
    return found;
  }
}
