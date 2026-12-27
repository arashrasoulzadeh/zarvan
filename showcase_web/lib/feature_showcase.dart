import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart' hide Action, Velocity;
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart' hide Text;
import 'package:zarvan_flutter/zarvan_flutter.dart' as ztext
    show Text, TextAlignment;
import 'package:zarvan_physics/zarvan_physics.dart';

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

/// Interactive showcase scene catalog.
enum ShowcaseSceneId {
  physics(
    'Physics & Raycast',
    'raycastTileMap, raycastEntitiesAll, hit normals, RigidBodyWorld2D',
    Icons.radar,
  ),
  rendering(
    'Rendering & Y-Sort',
    'EngineView.ySort, zIndex, Shape primitives (ribbon/diamond/ring)',
    Icons.layers,
  ),
  camera(
    'Camera & Rotation',
    'Camera.rotation, zoom, shake(), worldToScreen / screenToWorld',
    Icons.videocam,
  ),
  lighting(
    'Lighting & Particles',
    'Light2D point/cone/tint, LightFlickerSystem, ParticleEmitter',
    Icons.wb_incandescent,
  ),
  postFx(
    'Post-FX & Shaders',
    'PostProcessed (ColorGrade/Vignette/Scanlines) & ShaderPostFx',
    Icons.auto_fix_high,
  ),
  procedural(
    'Procedural Gen',
    'ValueNoise2D/fbm, MazeGenerator, BSPGenerator, CellularAutomata',
    Icons.grid_4x4,
  ),
  aiInput(
    'Input, AI & Replay',
    'InputBuffer, deterministic BTRandomSelector/Sequence, JSON snapshot',
    Icons.psychology,
  );

  const ShowcaseSceneId(this.title, this.subtitle, this.icon);
  final String title;
  final String subtitle;
  final IconData icon;
}

/// Responsive multi-scene feature showcase with a live debugger in every scene.
///
/// Adapts between Desktop (>=960px: sidebar + stage + docked debugger),
/// Tablet (600..959px: top tabs + stage + collapsible debugger), and
/// Mobile (<600px: compact selector + stage + bottom tabbed debugger).
class FeatureShowcaseApp extends StatefulWidget {
  const FeatureShowcaseApp({super.key, this.initialScene});

  final String? initialScene;

  @override
  State<FeatureShowcaseApp> createState() => _FeatureShowcaseAppState();
}

class _FeatureShowcaseAppState extends State<FeatureShowcaseApp> {
  static const double _worldW = 800;
  static const double _worldH = 480;

  late ShowcaseSceneId _activeScene;
  late World _world;
  late Camera _camera;
  final AtlasRegistry _atlas = AtlasRegistry();
  final FrameStats _frameStats = FrameStats();
  final InputBuffer _inputBuffer = InputBuffer(defaultWindowSeconds: 0.35);

  bool _showDebugger = true;
  bool _showSnapshot = false;
  bool _ySort = true;
  double _cameraRotationDeg = 0;
  double _ambientBrightness = 0.25;
  int _postFxPreset = 0; // 0=off, 1=grade+vignette, 2=crt, 3=bloom
  int _procMode = 0; // 0=maze, 1=noise, 2=bsp, 3=ca
  int _seed = 42;
  double _rayAngleDeg = 12;
  String _lastBtOrder = '—';
  String _lastConsumed = '—';
  String _lastRaycastSummary = '—';
  double _lastTickMs = 0;
  int _tickCount = 0;
  RigidBodyWorld2D? _rbWorld;
  TileMap? _rayTileMap;
  final List<EntityId> _rbEntities = [];

  @override
  void initState() {
    super.initState();
    _activeScene = _parseInitialScene(widget.initialScene);
    _rebuildScene();
  }

  ShowcaseSceneId _parseInitialScene(String? raw) {
    if (raw == null || raw.isEmpty) return ShowcaseSceneId.physics;
    for (final id in ShowcaseSceneId.values) {
      if (id.name.toLowerCase() == raw.toLowerCase()) return id;
    }
    return ShowcaseSceneId.physics;
  }

  void _rebuildScene() {
    _world = World(width: _worldW, height: _worldH);
    registerCoreComponents(_world);
    registerFlutterComponents(_world);
    registerPhysicsComponents(_world);
    installPhysicsSystems(_world);
    installRenderingSystems(_world);

    _camera = Camera(x: _worldW / 2, y: _worldH / 2, zoom: 1.0);
    _camera.rotation = _cameraRotationDeg * math.pi / 180;
    _rbWorld = null;
    _rayTileMap = null;
    _rbEntities.clear();
    _tickCount = 0;

    switch (_activeScene) {
      case ShowcaseSceneId.physics:
        _buildPhysicsScene();
      case ShowcaseSceneId.rendering:
        _buildRenderingScene();
      case ShowcaseSceneId.camera:
        _buildCameraScene();
      case ShowcaseSceneId.lighting:
        _buildLightingScene();
      case ShowcaseSceneId.postFx:
        _buildPostFxScene();
      case ShowcaseSceneId.procedural:
        _buildProceduralScene();
      case ShowcaseSceneId.aiInput:
        _buildAiInputScene();
    }
  }

  void _selectScene(ShowcaseSceneId scene) {
    if (_activeScene == scene) return;
    setState(() {
      _activeScene = scene;
      _showSnapshot = false;
      _rebuildScene();
    });
  }

  void _onPostTick(double dt, World world) {
    _tickCount++;
    _inputBuffer.update(dt);
    _lastTickMs = _frameStats.paintMs;

    if (_activeScene == ShowcaseSceneId.physics) {
      _stepPhysicsScene(dt);
    } else if (_activeScene == ShowcaseSceneId.camera) {
      _camera.rotation = _cameraRotationDeg * math.pi / 180;
    }

    if (_tickCount % 6 == 0 && mounted) {
      setState(() {});
    }
  }

  // ---------------------------------------------------------------------------
  // Scene 1: Physics & Raycast
  // ---------------------------------------------------------------------------
  void _buildPhysicsScene() {
    const cols = 10;
    const rows = 6;
    const tileW = 48.0;
    const tileH = 48.0;
    final tiles = List<int>.filled(cols * rows, 0);
    // Solid wall block on the right side for raycastTileMap hit normals.
    for (var r = 1; r <= 4; r++) {
      tiles[r * cols + 8] = 1;
    }
    _rayTileMap = TileMap(
      cols: cols,
      rows: rows,
      tileWidth: tileW,
      tileHeight: tileH,
      tiles: tiles,
      solidTileIds: {1},
    );

    // Draw tile wall visually
    for (var r = 1; r <= 4; r++) {
      _spawnRect(200 + 8 * tileW + tileW / 2, 100 + r * tileH + tileH / 2, tileW - 2, tileH - 2, 0xFF3E4C63);
    }

    // Two collider circles along the ray path for raycastEntitiesAll.
    for (final (x, y, r, color) in [
      (310.0, 240.0, 22.0, 0xFF4FC3F7),
      (430.0, 240.0, 26.0, 0xFFFFB74D),
    ]) {
      final id = _world.spawn();
      _world.setComponent(id, Position(x, y));
      _world.setComponent(id, Collider(r));
      _world.setComponent(id, Shape(kind: ShapeKind.circle, width: r * 2, height: r * 2, colorArgb: color));
    }

    // Circular rigid bodies in RigidBodyWorld2D bouncing horizontally.
    final rb = RigidBodyWorld2D(
      leftBound: 60,
      rightBound: 740,
      forces: [GravityForce(gx: 0, gy: 240)],
    );
    for (var i = 0; i < 4; i++) {
      final body = RigidBody2D(
        x: 140.0 + i * 95,
        y: 120.0 + (i.isEven ? 0 : 40),
        vx: (i.isEven ? 110 : -90),
        radius: 18,
        restitution: 0.85,
      );
      rb.add(body);
      final e = _world.spawn();
      _world.setComponent(e, Position(body.x, body.y));
      _world.setComponent(
        e,
        Shape(kind: ShapeKind.circle, width: 36, height: 36, colorArgb: 0xFF81C784),
      );
      _rbEntities.add(e);
    }
    _rbWorld = rb;
    _spawnLabel(28, 22, 'PHYSICS & RAYCAST', 18, 0xFFFFFFFF);
    _spawnLabel(28, 46, 'raycastTileMap + raycastEntitiesAll + hit normals + RigidBodyWorld2D', 11, 0xFFC8A66A);
  }

  void _stepPhysicsScene(double dt) {
    final rb = _rbWorld;
    if (rb != null) {
      rb.step(dt);
      for (var i = 0; i < rb.bodies.length && i < _rbEntities.length; i++) {
        final b = rb.bodies[i];
        if (b.y > 410) {
          b.y = 410;
          b.vy = -b.vy.abs() * 0.88;
        }
        _world.setComponent(_rbEntities[i], Position(b.x, b.y));
      }
    }

    final rad = _rayAngleDeg * math.pi / 180;
    const fromX = 110.0;
    const fromY = 240.0;
    final toX = fromX + math.cos(rad) * 580;
    final toY = fromY + math.sin(rad) * 580;

    final hits = raycastEntitiesAll(
      _world,
      fromX: fromX,
      fromY: fromY,
      toX: toX,
      toY: toY,
    );
    final tileHit = _rayTileMap == null
        ? null
        : raycastTileMap(_rayTileMap!, Position(200, 100), fromX, fromY, toX, toY);
    final hitN = tileHit == null
        ? 'none'
        : '(${tileHit.normalX.toStringAsFixed(1)}, ${tileHit.normalY.toStringAsFixed(1)})';
    _lastRaycastSummary = 'entities=${hits.length}, tileNormal=$hitN';
  }

  // ---------------------------------------------------------------------------
  // Scene 2: Rendering & Y-Sort
  // ---------------------------------------------------------------------------
  void _buildRenderingScene() {
    final ys = [160.0, 210.0, 260.0, 310.0, 360.0];
    final colors = [0xFF5C6BC0, 0xFF26A69A, 0xFFFFCA28, 0xFFEF5350, 0xFFAB47BC];
    for (var i = 0; i < ys.length; i++) {
      final id = _world.spawn();
      _world.setComponent(id, Position(220.0 + i * 75, ys[i]));
      _world.setComponent(
        id,
        Shape(
          kind: i.isEven ? ShapeKind.roundedRect : ShapeKind.diamond,
          width: 72,
          height: 92,
          cornerRadius: 12,
          colorArgb: colors[i],
          zIndex: 0,
        ),
      );
    }

    // Ring & quadratic ribbon primitives
    final ring = _world.spawn();
    _world.setComponent(ring, Position(130, 250));
    _world.setComponent(
      ring,
      Shape(
        kind: ShapeKind.ring,
        width: 80,
        height: 80,
        strokeWidth: 6,
        colorArgb: 0xFF4DD0E1,
      ),
    );
    final ribbon = _world.spawn();
    _world.setComponent(ribbon, Position(120, 370));
    _world.setComponent(
      ribbon,
      Shape(
        kind: ShapeKind.ribbon,
        strokeWidth: 8,
        colorArgb: 0xFFFF8A65,
        points: const [
          0, 0,
          120, -40,
          260, 20,
          420, -30,
          560, 0,
        ],
      ),
    );

    _spawnLabel(28, 22, 'RENDERING & Y-SORT', 18, 0xFFFFFFFF);
    _spawnLabel(28, 46, 'ySort=$_ySort · ShapeKind: roundedRect, diamond, ring, ribbon', 11, 0xFFC8A66A);
  }

  // ---------------------------------------------------------------------------
  // Scene 3: Camera & Rotation
  // ---------------------------------------------------------------------------
  void _buildCameraScene() {
    for (var gx = 120.0; gx <= 680; gx += 80) {
      for (var gy = 100.0; gy <= 380; gy += 70) {
        _spawnRect(gx, gy, 56, 46, ((gx + gy).toInt() ~/ 70).isEven ? 0xFF28354A : 0xFF394D6A);
      }
    }
    _spawnRect(400, 240, 24, 24, 0xFFFFD54F);
    _spawnLabel(28, 22, 'CAMERA & ROTATION', 18, 0xFFFFFFFF);
    _spawnLabel(28, 46, 'Adjust rotation / zoom / shake in the Debugger panel', 11, 0xFFC8A66A);
  }

  // ---------------------------------------------------------------------------
  // Scene 4: Lighting & Particles
  // ---------------------------------------------------------------------------
  void _buildLightingScene() {
    _spawnRect(400, 240, 720, 340, 0xFF263238);
    for (var x = 140.0; x <= 660; x += 130) {
      _spawnRect(x, 240, 44, 140, 0xFF546E7A);
    }

    final torch1 = _world.spawn();
    _world.setComponent(torch1, Position(220, 210));
    _world.setComponent(
      torch1,
      Light2D(
        radius: 220,
        intensity: 1.0,
        colorArgb: 0xCCFF9800,
        flickerSpeed: 6,
        flickerAmount: 0.25,
      ),
    );

    final torch2 = _world.spawn();
    _world.setComponent(torch2, Position(580, 250));
    _world.setComponent(
      torch2,
      Light2D(
        radius: 240,
        intensity: 1.0,
        colorArgb: 0xCC4FC3F7,
        coneAngle: math.pi / 2.2,
        coneDirection: math.pi,
      ),
    );

    final emitter = _world.spawn();
    _world.setComponent(emitter, Position(400, 320));
    _world.setComponent(
      emitter,
      ParticlePresets.smoke(colorArgb: 0xFFFFD54F)..rate = 28,
    );

    _spawnLabel(28, 22, 'LIGHTING & PARTICLES', 18, 0xFFFFFFFF);
    _spawnLabel(28, 46, 'Light2D point + cone + tint + LightFlicker + ParticleEmitter', 11, 0xFFC8A66A);
  }

  // ---------------------------------------------------------------------------
  // Scene 5: Post-FX & Shaders
  // ---------------------------------------------------------------------------
  void _buildPostFxScene() {
    final palette = [0xFFEF5350, 0xFFFFCA28, 0xFF66BB6A, 0xFF42A5F5, 0xFFAB47BC];
    for (var i = 0; i < 5; i++) {
      _spawnRect(140.0 + i * 130, 250, 96, 180, palette[i]);
    }
    final glow = _world.spawn();
    _world.setComponent(glow, Position(400, 240));
    _world.setComponent(
      glow,
      ShaderEffect(kind: ShaderEffect.orb, width: 150, height: 150),
    );
    _spawnLabel(28, 22, 'POST-FX & SHADERS', 18, 0xFFFFFFFF);
    _spawnLabel(28, 46, 'Switch presets in Debugger: Off / Grade / CRT / Bloom', 11, 0xFFC8A66A);
  }

  // ---------------------------------------------------------------------------
  // Scene 6: Procedural Generation
  // ---------------------------------------------------------------------------
  void _buildProceduralScene() {
    const cols = 25;
    const rows = 15;
    const cellW = 24.0;
    const cellH = 22.0;
    const startX = 100.0;
    const startY = 85.0;

    Map<int, int> tiles;
    String modeName;
    if (_procMode == 0) {
      modeName = 'MazeGenerator';
      tiles = MazeGenerator(seed: _seed).generate(cols, rows);
    } else if (_procMode == 1) {
      modeName = 'ValueNoise2D.fbm';
      final noise = ValueNoise2D(seed: _seed);
      tiles = <int, int>{};
      for (var y = 0; y < rows; y++) {
        for (var x = 0; x < cols; x++) {
          final v = noise.fbm(x * 0.22, y * 0.22, octaves: 4);
          tiles[y * cols + x] = v > 0.52 ? 2 : 1;
        }
      }
    } else if (_procMode == 2) {
      modeName = 'BSPGenerator';
      tiles = BSPGenerator(seed: _seed).generate(cols, rows);
    } else {
      modeName = 'CellularAutomata';
      final caList = CellularAutomataGenerator(seed: _seed).generate(cols, rows);
      tiles = {for (var i = 0; i < caList.length; i++) i: caList[i]};
    }

    for (var y = 0; y < rows; y++) {
      for (var x = 0; x < cols; x++) {
        final t = tiles[y * cols + x] ?? 2;
        _spawnRect(
          startX + x * cellW + cellW / 2,
          startY + y * cellH + cellH / 2,
          cellW - 1.5,
          cellH - 1.5,
          t == 2 ? 0xFF2B3447 : 0xFF7CB342,
        );
      }
    }
    _spawnLabel(28, 22, 'PROCEDURAL GEN · $modeName', 18, 0xFFFFFFFF);
    _spawnLabel(28, 46, 'Seed=$_seed · Deterministic tile grid ($cols x $rows)', 11, 0xFFC8A66A);
  }

  // ---------------------------------------------------------------------------
  // Scene 7: Input, AI & Replay
  // ---------------------------------------------------------------------------
  void _buildAiInputScene() {
    _spawnRect(400, 240, 680, 280, 0xFF1A2230);
    final e = _world.spawn();
    _world.setComponent(e, Position(400, 240));
    _world.setComponent(
      e,
      Shape(kind: ShapeKind.diamond, width: 56, height: 56, colorArgb: 0xFF29B6F6),
    );
    _spawnLabel(28, 22, 'INPUT, AI & REPLAY', 18, 0xFFFFFFFF);
    _spawnLabel(28, 46, 'InputBuffer + deterministic BTRandomSelector + World.toJson()', 11, 0xFFC8A66A);
  }

  void _rollDeterministicBt() {
    final log = <String>[];
    final e = _world.spawn();
    final ctx = BTContext(
      WorldView(_world),
      e,
      blackboard: {'_bt_rng': DeterministicRandom(_seed)},
    );
    final node = BTRandomSelector(
      id: 'showcase_sel',
      children: [
        _LogBtNode('Patrol', log),
        _LogBtNode('Chase', log),
        _LogBtNode('Guard', log),
        _LogBtNode('Flee', log),
      ],
    );
    node.tick(ctx);
    _world.destroy(e);
    setState(() {
      _lastBtOrder = log.join(' → ');
    });
  }

  void _spawnRect(double x, double y, double w, double h, int color) {
    final id = _world.spawn();
    _world.setComponent(id, Position(x, y));
    _world.setComponent(
      id,
      Shape(kind: ShapeKind.roundedRect, width: w, height: h, cornerRadius: 4, colorArgb: color),
    );
  }

  void _spawnLabel(double x, double y, String text, double size, int color) {
    final id = _world.spawn();
    _world.setComponent(id, Position(x, y));
    _world.setComponent(
      id,
      ztext.Text(
        text,
        fontSize: size,
        colorArgb: color,
        screenSpace: true,
        align: ztext.TextAlignment.left,
        zIndex: 100,
      ),
    );
  }

  Widget _wrapPostFx(Widget child) {
    if (_activeScene != ShowcaseSceneId.postFx) return child;
    return switch (_postFxPreset) {
      1 => PostProcessed(
        effects: const [
          ColorGrade(saturation: 0.65, brightness: 0.9, tint: Color(0xFF90CAF9)),
          Vignette(strength: 0.55),
          Scanlines(opacity: 0.14),
        ],
        child: child,
      ),
      2 => ShaderPostProcessed(fx: const ShaderPostFx.crt(), child: child),
      3 => ShaderPostProcessed(fx: const ShaderPostFx.bloomOnly(), child: child),
      _ => child,
    };
  }

  Widget _buildStage() {
    final view = EngineView(
      key: ValueKey('${_activeScene.name}_${_ySort}_${_seed}_$_procMode'),
      world: _world,
      atlasRegistry: _atlas,
      camera: _camera,
      ySort: _ySort,
      backgroundColor: const Color(0xFF0E131B),
      ambientBrightness:
          _activeScene == ShowcaseSceneId.lighting ? _ambientBrightness : 1.0,
      frameStats: _frameStats,
      viewportConfig: const ViewportConfig.fittingWorld(_worldW, _worldH),
      onPostTick: _onPostTick,
    );
    return ClipRect(child: _wrapPostFx(view));
  }

  Widget _buildSceneList({required bool vertical}) {
    if (vertical) {
      return ListView(
        padding: const EdgeInsets.all(8),
        children: [
          for (final scene in ShowcaseSceneId.values)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: ListTile(
                dense: true,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                selected: _activeScene == scene,
                selectedTileColor: const Color(0xFF23324A),
                leading: Icon(scene.icon, size: 18, color: const Color(0xFFC8A66A)),
                title: Text(
                  scene.title,
                  style: const TextStyle(fontSize: 13, color: Colors.white),
                ),
                onTap: () => _selectScene(scene),
              ),
            ),
        ],
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Row(
        children: [
          for (final scene in ShowcaseSceneId.values)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ChoiceChip(
                avatar: Icon(scene.icon, size: 15, color: const Color(0xFFC8A66A)),
                label: Text(scene.title, style: const TextStyle(fontSize: 12)),
                selected: _activeScene == scene,
                onSelected: (_) => _selectScene(scene),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildDebugger(ShowcaseTier tier, Size viewport) {
    final snapshotPreview = _showSnapshot
        ? const JsonEncoder.withIndent('  ')
            .convert(_world.toJson())
            .split('\n')
            .take(18)
            .join('\n')
        : '';

    return Container(
      color: const Color(0xFF141A24),
      padding: const EdgeInsets.all(10),
      child: ListView(
        children: [
          Row(
            children: [
              const Icon(Icons.bug_report, size: 16, color: Color(0xFFC8A66A)),
              const SizedBox(width: 6),
              const Text(
                'LIVE DEBUGGER',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFF23324A),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  '${tier.label} ${viewport.width.toInt()}×${viewport.height.toInt()}',
                  style: const TextStyle(fontSize: 10, color: Color(0xFFC8A66A)),
                ),
              ),
            ],
          ),
          const Divider(color: Color(0xFF263248), height: 14),
          _metric('Scene', _activeScene.title),
          _metric('Entities', '${_world.entities.count}'),
          _metric('Ticks', '$_tickCount'),
          _metric('Paint ms', _lastTickMs.toStringAsFixed(2)),
          _metric(
            'Camera',
            '(${_camera.x.toInt()}, ${_camera.y.toInt()}) z=${_camera.zoom.toStringAsFixed(2)} rot=${_cameraRotationDeg.toInt()}°',
          ),
          const SizedBox(height: 8),
          ..._buildSceneControls(),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => setState(() => _showSnapshot = !_showSnapshot),
            icon: const Icon(Icons.data_object, size: 15),
            label: Text(
              _showSnapshot ? 'Hide JSON Snapshot' : 'Inspect JSON Snapshot',
              style: const TextStyle(fontSize: 11),
            ),
          ),
          if (_showSnapshot)
            Container(
              margin: const EdgeInsets.only(top: 6),
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: const Color(0xFF0C1017),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                snapshotPreview,
                style: const TextStyle(
                  fontSize: 10,
                  fontFamily: 'monospace',
                  color: Color(0xFF90CAF9),
                ),
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _buildSceneControls() {
    switch (_activeScene) {
      case ShowcaseSceneId.physics:
        return [
          _metric('Raycast', _lastRaycastSummary),
          Text('Ray angle: ${_rayAngleDeg.toInt()}°', style: const TextStyle(fontSize: 11, color: Colors.white70)),
          Slider(
            value: _rayAngleDeg,
            min: -35,
            max: 35,
            onChanged: (v) => setState(() => _rayAngleDeg = v),
          ),
        ];
      case ShowcaseSceneId.rendering:
        return [
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('EngineView.ySort', style: TextStyle(fontSize: 12, color: Colors.white)),
            value: _ySort,
            onChanged: (v) => setState(() {
              _ySort = v;
              _rebuildScene();
            }),
          ),
        ];
      case ShowcaseSceneId.camera:
        return [
          Text('Rotation: ${_cameraRotationDeg.toInt()}°', style: const TextStyle(fontSize: 11, color: Colors.white70)),
          Slider(
            value: _cameraRotationDeg,
            min: -180,
            max: 180,
            onChanged: (v) => setState(() {
              _cameraRotationDeg = v;
              _camera.rotation = v * math.pi / 180;
            }),
          ),
          Text('Zoom: ${_camera.zoom.toStringAsFixed(2)}x', style: const TextStyle(fontSize: 11, color: Colors.white70)),
          Slider(
            value: _camera.zoom,
            min: 0.5,
            max: 2.0,
            onChanged: (v) => setState(() => _camera.zoom = v),
          ),
          ElevatedButton(
            onPressed: () => _camera.shake(magnitude: 14, duration: 0.35),
            child: const Text('Trigger Camera Shake', style: TextStyle(fontSize: 11)),
          ),
        ];
      case ShowcaseSceneId.lighting:
        return [
          Text('Ambient: ${_ambientBrightness.toStringAsFixed(2)}', style: const TextStyle(fontSize: 11, color: Colors.white70)),
          Slider(
            value: _ambientBrightness,
            min: 0.05,
            max: 1.0,
            onChanged: (v) => setState(() => _ambientBrightness = v),
          ),
        ];
      case ShowcaseSceneId.postFx:
        return [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final (idx, label) in [(0, 'Off'), (1, 'Grade'), (2, 'CRT'), (3, 'Bloom')])
                ChoiceChip(
                  label: Text(label, style: const TextStyle(fontSize: 11)),
                  selected: _postFxPreset == idx,
                  onSelected: (_) => setState(() => _postFxPreset = idx),
                ),
            ],
          ),
        ];
      case ShowcaseSceneId.procedural:
        return [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final (idx, label) in [(0, 'Maze'), (1, 'Noise'), (2, 'BSP'), (3, 'CA')])
                ChoiceChip(
                  label: Text(label, style: const TextStyle(fontSize: 11)),
                  selected: _procMode == idx,
                  onSelected: (_) => setState(() {
                    _procMode = idx;
                    _rebuildScene();
                  }),
                ),
            ],
          ),
          const SizedBox(height: 6),
          ElevatedButton(
            onPressed: () => setState(() {
              _seed++;
              _rebuildScene();
            }),
            child: Text('Next Seed ($_seed)', style: const TextStyle(fontSize: 11)),
          ),
        ];
      case ShowcaseSceneId.aiInput:
        return [
          _metric('Buffered jump', '${_inputBuffer.remainingSeconds('jump').toStringAsFixed(2)}s'),
          _metric('Last consume', _lastConsumed),
          _metric('BT order', _lastBtOrder),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              ElevatedButton(
                onPressed: () => setState(() => _inputBuffer.buffer('jump')),
                child: const Text('Buffer Jump', style: TextStyle(fontSize: 11)),
              ),
              OutlinedButton(
                onPressed: () => setState(() {
                  _lastConsumed = _inputBuffer.consume('jump') ? 'HIT' : 'EMPTY';
                }),
                child: const Text('Consume', style: TextStyle(fontSize: 11)),
              ),
              ElevatedButton(
                onPressed: () {
                  _seed++;
                  _rollDeterministicBt();
                },
                child: Text('Roll BT (seed $_seed)', style: const TextStyle(fontSize: 11)),
              ),
            ],
          ),
        ];
    }
  }

  Widget _metric(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 82,
            child: Text(label, style: const TextStyle(fontSize: 11, color: Colors.white54)),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 11, color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true),
      home: LayoutBuilder(
        builder: (context, constraints) {
          final size = Size(constraints.maxWidth, constraints.maxHeight);
          final tier = ShowcaseTier.fromWidth(size.width);

          return Scaffold(
            backgroundColor: const Color(0xFF0B0F16),
            appBar: AppBar(
              backgroundColor: const Color(0xFF141A24),
              toolbarHeight: tier == ShowcaseTier.mobile ? 46 : 52,
              title: Text(
                'ZARVAN Feature Showcase · ${_activeScene.title}',
                style: TextStyle(fontSize: tier == ShowcaseTier.mobile ? 13 : 15),
              ),
              actions: [
                if (tier != ShowcaseTier.desktop)
                  IconButton(
                    tooltip: 'Toggle Debugger',
                    icon: Icon(_showDebugger ? Icons.bug_report : Icons.bug_report_outlined),
                    onPressed: () => setState(() => _showDebugger = !_showDebugger),
                  ),
              ],
            ),
            body: switch (tier) {
              ShowcaseTier.desktop => Row(
                children: [
                  SizedBox(width: 210, child: _buildSceneList(vertical: true)),
                  const VerticalDivider(width: 1, color: Color(0xFF263248)),
                  Expanded(child: _buildStage()),
                  const VerticalDivider(width: 1, color: Color(0xFF263248)),
                  SizedBox(width: 270, child: _buildDebugger(tier, size)),
                ],
              ),
              ShowcaseTier.tablet => Column(
                children: [
                  _buildSceneList(vertical: false),
                  Expanded(
                    child: Row(
                      children: [
                        Expanded(child: _buildStage()),
                        if (_showDebugger) ...[
                          const VerticalDivider(width: 1, color: Color(0xFF263248)),
                          SizedBox(width: 240, child: _buildDebugger(tier, size)),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              ShowcaseTier.mobile => Column(
                children: [
                  _buildSceneList(vertical: false),
                  Expanded(flex: 3, child: _buildStage()),
                  if (_showDebugger) ...[
                    const Divider(height: 1, color: Color(0xFF263248)),
                    Expanded(flex: 2, child: _buildDebugger(tier, size)),
                  ],
                ],
              ),
            },
          );
        },
      ),
    );
  }
}

class _LogBtNode extends BTNode {
  _LogBtNode(this.label, this.log);
  final String label;
  final List<String> log;

  @override
  BTStatus tick(BTContext context) {
    log.add(label);
    return BTStatus.failure;
  }

  @override
  Map<String, dynamic> toJson() => {'type': 'log', 'label': label};
}
