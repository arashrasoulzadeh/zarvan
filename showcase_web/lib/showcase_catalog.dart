import 'package:flutter/material.dart';

/// Responsive layout tier selected from the active viewport width.
enum ShowcaseTier {
  desktop,
  tablet,
  mobile;

  static ShowcaseTier fromWidth(double width) {
    if (width >= 960) return ShowcaseTier.desktop;
    if (width >= 600) return ShowcaseTier.tablet;
    return ShowcaseTier.mobile;
  }

  String get label => switch (this) {
    ShowcaseTier.desktop => 'Desktop',
    ShowcaseTier.tablet => 'Tablet',
    ShowcaseTier.mobile => 'Mobile',
  };
}

/// Logical category used for filter chips and grouping in the showcase.
enum ShowcaseCategory {
  all('All'),
  core('Core & ECS'),
  physics('Physics'),
  rendering('Rendering'),
  fx('FX & Shaders'),
  audioInput('Audio & Input'),
  aiStrategy('AI & Strategy'),
  dataNet('Data & Net'),
  gameplay('Gameplay'),
  studioTools('Studio & Tools');

  const ShowcaseCategory(this.label);
  final String label;
}

/// Complete catalog of 26 interactive scenes covering every ZARVAN subsystem.
enum ShowcaseSceneId {
  ecs(
    'ECS & World Step',
    'Entities, Position, Velocity, FixedStepper, burst spawn & speed',
    ShowcaseCategory.core,
    'zarvan_core',
    Icons.memory,
    ['ecs', 'world', 'entity', 'component', 'system', 'fixed stepper'],
  ),
  variables(
    'Variables & Rules',
    'VariableStore (game/scene/entity scopes), typed rules & live edits',
    ShowcaseCategory.core,
    'zarvan_core',
    Icons.tune,
    ['variable', 'store', 'rule', 'scope', 'hook', 'signal'],
  ),
  hierarchy(
    'Hierarchy, Tags & Events',
    'Parent/child nodes, Name, EntityTags & live EventBus counter',
    ShowcaseCategory.core,
    'zarvan_core',
    Icons.account_tree,
    ['hierarchy', 'name', 'tags', 'event', 'bus', 'query'],
  ),
  replay(
    'Deterministic Replay',
    'DeterministicRandom seeded sequences & reproducible snapshots',
    ShowcaseCategory.core,
    'zarvan_core',
    Icons.replay,
    ['replay', 'deterministic', 'random', 'seed', 'snapshot'],
  ),
  collisions(
    'Collision & Spatial Hash',
    'CollisionSystem circle bounce, SpatialHash broadphase & speed',
    ShowcaseCategory.physics,
    'zarvan_physics',
    Icons.bubble_chart,
    ['collision', 'spatial', 'hash', 'pushable', 'bounce', 'group'],
  ),
  raycast(
    'Raycast & Hit Normals',
    'raycastTileMap, raycastEntitiesAll & unit hit normals',
    ShowcaseCategory.physics,
    'zarvan_physics',
    Icons.radar,
    ['raycast', 'normal', 'line of sight', 'tilemap', 'multi-hit'],
  ),
  rigidBodies(
    'RigidBodyWorld2D & Forces',
    'RigidBody2D discs, Gravity, Wind, Vortex & radial explosions',
    ShowcaseCategory.physics,
    'zarvan_physics',
    Icons.sports_soccer,
    ['rigid', 'body', 'gravity', 'wind', 'vortex', 'impulse', 'explosion'],
  ),
  jointsRope(
    'VerletRope & Joints',
    'SoA VerletRope simulation with live wind, gravity & sway',
    ShowcaseCategory.physics,
    'zarvan_physics',
    Icons.linear_scale,
    ['verlet', 'rope', 'joint', 'spring', 'rod', 'tether'],
  ),
  procedural(
    'Procedural Generation',
    'MazeGenerator, ValueNoise2D/fbm, BSPGenerator & CellularAutomata',
    ShowcaseCategory.physics,
    'zarvan_physics',
    Icons.grid_4x4,
    ['procedural', 'maze', 'noise', 'fbm', 'bsp', 'cellular', 'wfc'],
  ),
  rendering(
    'Sprites, Shapes & Y-Sort',
    'EngineView.ySort, zIndex, ShapeKind (circle/rect/ring/diamond/ribbon)',
    ShowcaseCategory.rendering,
    'zarvan_rendering',
    Icons.layers,
    ['sprite', 'shape', 'ySort', 'zIndex', 'ribbon', 'diamond', 'ring'],
  ),
  camera(
    'Camera, Rig & Rotation',
    'Camera.rotation, zoom, shake() intensity/duration & projection',
    ShowcaseCategory.rendering,
    'zarvan_rendering',
    Icons.videocam,
    ['camera', 'rotation', 'zoom', 'shake', 'rig', 'viewport'],
  ),
  parallax(
    'Parallax & Viewport',
    'Multi-layer ParallaxLayer scrolling & ViewportConfig fit modes',
    ShowcaseCategory.rendering,
    'zarvan_rendering',
    Icons.view_carousel,
    ['parallax', 'viewport', 'fit', 'letterbox', 'scroll'],
  ),
  tilemap(
    'TileMap & Autotile',
    'Orthogonal TileMap, 4-bit autotile bitmask preview & animations',
    ShowcaseCategory.rendering,
    'zarvan_rendering',
    Icons.dashboard,
    ['tilemap', 'autotile', 'bitmask', 'tmx', 'tile animation'],
  ),
  lighting(
    'Lighting & Day/Night',
    'Light2D point/cone/flicker & DayNightCycle hour/weather',
    ShowcaseCategory.fx,
    'zarvan_rendering',
    Icons.wb_incandescent,
    ['light', 'shadow', 'day', 'night', 'weather', 'flicker', 'cone'],
  ),
  particles(
    'Particles & Presets',
    'ParticleEmitter presets (smoke/explosion/sparks/dust) & rate',
    ShowcaseCategory.fx,
    'zarvan_rendering',
    Icons.blur_on,
    ['particle', 'emitter', 'explosion', 'sparks', 'smoke', 'dust'],
  ),
  postFx(
    'Post-FX & Colorblind',
    'PostProcessed, ShaderPostFx (CRT/Bloom) & colorblindFiltered',
    ShowcaseCategory.fx,
    'zarvan_rendering',
    Icons.auto_fix_high,
    ['postfx', 'shader', 'crt', 'bloom', 'vignette', 'colorblind', 'grade'],
  ),
  shaderEffects(
    'Procedural ShaderEffects',
    'All 20 built-in .frag ShaderEffect kinds with live sizing',
    ShowcaseCategory.fx,
    'zarvan_rendering',
    Icons.flare,
    ['shader', 'effect', 'frag', 'portal', 'orb', 'aurora', 'ink', 'kashi'],
  ),
  inputBuffer(
    'Input & InputBuffer',
    'InputBuffer window tuning, consume, contexts & gamepad mapping',
    ShowcaseCategory.audioInput,
    'zarvan_flutter',
    Icons.gamepad,
    ['input', 'buffer', 'gamepad', 'remap', 'joystick', 'haptics'],
  ),
  audioSpatial(
    'Audio & Reverb Zones',
    'AudioBus mix, spatial attenuation, Doppler pitch & ReverbZone',
    ShowcaseCategory.audioInput,
    'zarvan_flutter',
    Icons.volume_up,
    ['audio', 'bus', 'spatial', 'doppler', 'reverb', 'attenuation'],
  ),
  aiBtFsm(
    'Behavior Trees & FSM',
    'Deterministic BTRandomSelector/Sequence, StateMachine & Steering',
    ShowcaseCategory.aiStrategy,
    'zarvan_core',
    Icons.psychology,
    ['ai', 'behavior tree', 'fsm', 'state machine', 'steering', 'bt'],
  ),
  pathfinding(
    'Pathfinding & Flow Fields',
    'A* GridNavigator with live wall toggling & path reset',
    ShowcaseCategory.aiStrategy,
    'zarvan_core',
    Icons.route,
    ['pathfinding', 'astar', 'grid', 'flow field', 'navigation', 'strategy'],
  ),
  dialogueI18n(
    'Dialogue, I18n & RTL',
    'Branching DialogueNode graph & Localization (EN / FA RTL)',
    ShowcaseCategory.dataNet,
    'zarvan_core',
    Icons.translate,
    ['dialogue', 'localization', 'i18n', 'rtl', 'persian', 'arabic'],
  ),
  databaseSave(
    'Persistence, DB & Ops',
    'Pure-Dart JSON Database, SaveGame codec & World.toJson() snapshots',
    ShowcaseCategory.dataNet,
    'zarvan_core',
    Icons.storage,
    ['database', 'save', 'json', 'migration', 'encryption', 'ops'],
  ),
  networking(
    'Networking & Rollback',
    'LoopbackLink latency/jitter/drop sim & RollbackSession stats',
    ShowcaseCategory.dataNet,
    'zarvan_core',
    Icons.wifi,
    ['network', 'udp', 'websocket', 'rollback', 'lobby', 'lag'],
  ),
  gameplayGenres(
    'Gameplay Genres',
    'Platformer, Strategy, Idle, Quiz, Match-3, Factory & Achievements',
    ShowcaseCategory.gameplay,
    'zarvan_gameplay',
    Icons.sports_esports,
    ['platformer', 'strategy', 'idle', 'quiz', 'match3', 'factory', 'achievement'],
  ),
  studioTools(
    'Studio, CLI, Ads & Analytics',
    'zarvan_studio (LSP/DAP/editors), zarvan_tools (MCP/CLI/build)',
    ShowcaseCategory.studioTools,
    'zarvan_studio',
    Icons.build_circle,
    ['studio', 'cli', 'mcp', 'build', 'lsp', 'dap', 'ads', 'analytics'],
  ),
  navMeshRvo(
    'NavMesh2D & RVO Avoidance',
    'Polygon A*, dynamic obstacles & reciprocal velocity avoidance',
    ShowcaseCategory.aiStrategy,
    'zarvan_physics',
    Icons.alt_route,
    ['navmesh', 'rvo', 'orca', 'avoidance', 'polygon', 'astar', 'p2'],
  ),
  extendedJoints(
    'Extended Joints & Force Fields',
    'hinge, prismatic, weld, wheel, gear, pulley & ForceFieldSystem',
    ShowcaseCategory.physics,
    'zarvan_physics',
    Icons.settings_input_component,
    ['hinge', 'prismatic', 'weld', 'wheel', 'gear', 'pulley', 'force', 'p2'],
  ),
  curvesParticles(
    'Bézier Curves & Particle Trails',
    'ShapeKind.cubicBezier, texturedPolygon, colorRamp & sub-emitters',
    ShowcaseCategory.fx,
    'zarvan_rendering',
    Icons.gesture,
    ['bezier', 'curve', 'textured', 'ramp', 'trail', 'sub-emitter', 'p2'],
  ),
  keyframeStemBinary(
    'Keyframes, StemMixer & Binary',
    'FloatKeyframeTrack, BeatClock StemMixer & BinaryWriter/Reader',
    ShowcaseCategory.dataNet,
    'zarvan_core',
    Icons.timeline,
    ['keyframe', 'ease', 'stem', 'beat', 'binary', 'codec', 'p3'],
  );

  const ShowcaseSceneId(
    this.title,
    this.subtitle,
    this.category,
    this.packageName,
    this.icon,
    this.keywords,
  );

  final String title;
  final String subtitle;
  final ShowcaseCategory category;
  final String packageName;
  final IconData icon;
  final List<String> keywords;

  bool matches(String query, ShowcaseCategory filter) {
    if (filter != ShowcaseCategory.all && category != filter) return false;
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return title.toLowerCase().contains(q) ||
        subtitle.toLowerCase().contains(q) ||
        category.label.toLowerCase().contains(q) ||
        packageName.toLowerCase().contains(q) ||
        name.toLowerCase().contains(q) ||
        keywords.any((k) => k.toLowerCase().contains(q));
  }
}

/// Counts scenes matching [query] for a given [category].
int countScenesForCategory(ShowcaseCategory category, String query) =>
    ShowcaseSceneId.values.where((s) => s.matches(query, category)).length;
