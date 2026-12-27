import 'dart:math' as math;

import 'package:flutter/material.dart' hide Action, Velocity;
import 'package:flutter/services.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart' hide Text;
import 'package:zarvan_flutter/zarvan_flutter.dart' as ztext
    show Text, TextAlignment;
import 'package:zarvan_physics/zarvan_physics.dart';

import 'showcase_agent_bridge.dart';
import 'showcase_audio.dart';
import 'showcase_catalog.dart';
import 'showcase_debugger.dart';

export 'showcase_catalog.dart';
export 'showcase_debugger.dart';

const List<String> _allShaderEffectKinds = [
  ShaderEffect.portal,
  ShaderEffect.orb,
  ShaderEffect.glow,
  ShaderEffect.shine,
  ShaderEffect.aurora,
  ShaderEffect.ornate,
  ShaderEffect.portrait,
  ShaderEffect.veil,
  ShaderEffect.ink,
  ShaderEffect.kashi,
  ShaderEffect.curtain,
  ShaderEffect.dust,
  ShaderEffect.mark,
  ShaderEffect.disc,
  ShaderEffect.cartouche,
  ShaderEffect.cloud,
  ShaderEffect.blossom,
  ShaderEffect.lapis,
  ShaderEffect.emblem,
  ShaderEffect.seal,
];

/// Responsive multi-scene feature showcase covering all 30 ZARVAN subsystems,
/// with search, category filters with counts, and a 3-tab Live Debugger
/// (Controls / Entities / JSON) plus always-visible Perf sparkline and Stats.
class FeatureShowcaseApp extends StatefulWidget {
  const FeatureShowcaseApp({
    super.key,
    this.initialScene,
    this.initialCategory,
    this.initialSearch,
    this.initialPaused = false,
    this.initialDebuggerTab,
    this.initialShowDebugger,
  });

  final String? initialScene;
  final String? initialCategory;
  final String? initialSearch;
  final bool initialPaused;
  final int? initialDebuggerTab;
  final bool? initialShowDebugger;

  @override
  State<FeatureShowcaseApp> createState() => _FeatureShowcaseAppState();
}

class _FeatureShowcaseAppState extends State<FeatureShowcaseApp> {
  static const double _worldW = 800;
  static const double _worldH = 480;

  late ShowcaseSceneId _activeScene;
  ShowcaseCategory _activeCategory = ShowcaseCategory.all;
  String _searchQuery = '';
  String _entityFilter = '';
  int _debuggerTab = 0; // 0=Controls, 1=Entities, 2=JSON
  bool _showDebugger = true;
  bool _paused = false;
  bool _logPaused = false;
  String _logFilter = '';
  int _studioPkgIdx = 0;
  int _parallaxLayers = 3;
  bool _showTileBitmask = true;
  int _dbRecords = 3;

  late World _world;
  late Camera _camera;
  final AtlasRegistry _atlas = AtlasRegistry();
  final FrameStats _frameStats = FrameStats();
  final ShowcasePerfBuffer _perf = ShowcasePerfBuffer(capacity: 90);
  final InputBuffer _inputBuffer = InputBuffer(defaultWindowSeconds: 0.45);
  final List<String> _eventLog = [];

  // Shared interactive customization state across scenes
  bool _ySort = true;
  double _cameraRotationDeg = 0;
  double _cameraShakeMag = 14;
  double _rayAngleDeg = 10;
  double _dayHour = 21.0;
  Weather _weather = Weather.clear;
  int _postFxPreset = 0;
  String _colorblindMode = 'none';
  int _shaderEffectIdx = 0;
  double _shaderSize = 220;
  int _procMode = 0;
  int _seed = 42;
  int _particlePreset = 0;
  double _particleRate = 32;
  double _audioDistance = 120;
  double _audioDopplerVel = 40;
  double _ropeWind = 90;
  double _ecsSpeed = 1.0;
  double _shapeStroke = 6;
  bool _vortexEnabled = true;
  double _vortexStrength = 220;
  double _bufferWindow = 0.45;
  String _lastBtOrder = '—';
  String _lastConsumed = '—';
  String _lastRaycastSummary = '—';
  String _dialogueNode = 'start';
  bool _rtlPreview = false;
  int _netLatencyMs = 45;
  int _netDropPct = 2;
  int _genreIndex = 0;
  int _eventCount = 0;
  int _varScore = 100;
  int _collisionCount = 0;
  int _tickCount = 0;
  double _lastPaintMs = 0;
  double _simTime = 0;

  DayNightCycle? _dayNight;
  RigidBodyWorld2D? _rbWorld;
  VerletRope? _rope;
  EntityId? _ropeLineEntity;
  EntityId? _rayBeamEntity;
  EntityId? _rayHitMarkerEntity;
  EntityId? _raySummaryEntity;
  EntityId? _collisionTextEntity;
  EntityId? _bufDotEntity;
  EntityId? _bufBarEntity;
  EntityId? _bufTextEntity;
  EntityId? _bufLastEntity;
  EntityId? _netPktA;
  EntityId? _netPktB;
  EntityId? _kfDotEntity;
  EntityId? _kfLabelEntity;
  EntityId? _stemDrumBar;
  EntityId? _stemBassBar;
  TileMap? _rayTileMap;
  final List<EntityId> _rbEntities = [];
  final List<EntityId> _ropeEntities = [];
  final List<(EntityId entity, double baseX, double speed)> _parallaxItems = [];
  final List<(EntityId bob, EntityId rod, double ax, double ay)> _jointRods = [];
  final Set<int> _blockedCells = {12, 13, 21, 29, 30};
  int _fsmStateIdx = 0;

  @override
  void initState() {
    super.initState();
    _activeScene = _parseInitialScene(widget.initialScene);
    if (widget.initialCategory != null) {
      for (final c in ShowcaseCategory.values) {
        if (c.name.toLowerCase() == widget.initialCategory!.toLowerCase()) {
          _activeCategory = c;
          break;
        }
      }
    }
    if (widget.initialSearch != null) _searchQuery = widget.initialSearch!;
    _paused = widget.initialPaused;
    if (widget.initialDebuggerTab != null) {
      _debuggerTab = widget.initialDebuggerTab!.clamp(0, 2);
    }
    if (widget.initialShowDebugger != null) {
      _showDebugger = widget.initialShowDebugger!;
    }
    _log('Initialized showcase on "${_activeScene.title}"');
    _rebuildScene();
    ShowcaseAgentBridge.install(
      ShowcaseAgentCallbacks(
        getState: _agentState,
        getLogs: (limit) => _eventLog.take(limit.clamp(0, 100)).toList(),
        getWorldSnapshot: () => _world.toJson(),
        selectScene: (id) {
          for (final s in ShowcaseSceneId.values) {
            if (s.name.toLowerCase() == id.toLowerCase()) {
              _selectScene(s);
              ShowcaseAgentBridge.publishDomState(_agentState());
              return true;
            }
          }
          return false;
        },
        setSearch: (q) {
          setState(() => _searchQuery = q);
          ShowcaseAgentBridge.publishDomState(_agentState());
        },
        setCategory: (cat) {
          for (final c in ShowcaseCategory.values) {
            if (c.name.toLowerCase() == cat.toLowerCase()) {
              setState(() => _activeCategory = c);
              ShowcaseAgentBridge.publishDomState(_agentState());
              return true;
            }
          }
          return false;
        },
        setPaused: (p) {
          setState(() => _paused = p);
          ShowcaseAgentBridge.publishDomState(_agentState());
        },
        setDebuggerTab: (t) {
          setState(() => _debuggerTab = t.clamp(0, 2));
          ShowcaseAgentBridge.publishDomState(_agentState());
        },
        setShowDebugger: (v) {
          setState(() => _showDebugger = v);
          ShowcaseAgentBridge.publishDomState(_agentState());
        },
        setControl: _setAgentControl,
        stepTicks: (ticks) {
          final n = ticks.clamp(1, 120);
          for (var i = 0; i < n; i++) {
            _world.step(1 / 60);
            _tickCount++;
            _simTime += 1 / 60;
          }
          setState(() {});
          ShowcaseAgentBridge.publishDomState(_agentState());
        },
        resetScene: () {
          setState(_rebuildScene);
          ShowcaseAgentBridge.publishDomState(_agentState());
        },
      ),
    );
  }

  @override
  void dispose() {
    ShowcaseAgentBridge.uninstall();
    super.dispose();
  }

  Map<String, dynamic> _agentState() => {
    'scene': _activeScene.name,
    'sceneTitle': _activeScene.title,
    'category': _activeCategory.name,
    'searchQuery': _searchQuery,
    'paused': _paused,
    'debuggerTab': _debuggerTab,
    'showDebugger': _showDebugger,
    'tick': _tickCount,
    'simTime': double.parse(_simTime.toStringAsFixed(3)),
    'entityCount': _world.entities.count,
    'collisionCount': _collisionCount,
    'eventCount': _eventCount,
    'paintMs': double.parse(_lastPaintMs.toStringAsFixed(3)),
    'filteredScenes': [for (final s in _filteredScenes) s.name],
    'recentLogs': _eventLog.take(10).toList(),
    'controls': {
      'ySort': _ySort,
      'cameraRotationDeg': _cameraRotationDeg,
      'cameraShakeMag': _cameraShakeMag,
      'rayAngleDeg': _rayAngleDeg,
      'dayHour': _dayHour,
      'postFxPreset': _postFxPreset,
      'colorblindMode': _colorblindMode,
      'shaderEffectIdx': _shaderEffectIdx,
      'shaderSize': _shaderSize,
      'procMode': _procMode,
      'seed': _seed,
      'particlePreset': _particlePreset,
      'particleRate': _particleRate,
      'audioDistance': _audioDistance,
      'audioDopplerVel': _audioDopplerVel,
      'ropeWind': _ropeWind,
      'ecsSpeed': _ecsSpeed,
      'shapeStroke': _shapeStroke,
      'vortexEnabled': _vortexEnabled,
      'vortexStrength': _vortexStrength,
      'bufferWindow': _bufferWindow,
      'rtlPreview': _rtlPreview,
      'netLatencyMs': _netLatencyMs,
      'netDropPct': _netDropPct,
      'parallaxLayers': _parallaxLayers,
      'showTileBitmask': _showTileBitmask,
      'genreIndex': _genreIndex,
      'studioPkgIdx': _studioPkgIdx,
      'varScore': _varScore,
      'dialogueNode': _dialogueNode,
      'logPaused': _logPaused,
      'logFilter': _logFilter,
      'entityFilter': _entityFilter,
    },
  };

  bool _setAgentControl(String key, dynamic value) {
    double asDouble(dynamic v) => (v as num).toDouble();
    int asInt(dynamic v) => (v as num).toInt();
    bool asBool(dynamic v) => v == true || v == 'true' || v == 1;
    var ok = true;
    setState(() {
      switch (key) {
        case 'ySort':
          _ySort = asBool(value);
        case 'cameraRotationDeg':
          _cameraRotationDeg = asDouble(value);
          _camera.rotation = _cameraRotationDeg * math.pi / 180;
        case 'cameraShakeMag':
          _cameraShakeMag = asDouble(value);
        case 'rayAngleDeg':
          _rayAngleDeg = asDouble(value);
        case 'dayHour':
          _dayHour = asDouble(value);
        case 'postFxPreset':
          _postFxPreset = asInt(value);
        case 'colorblindMode':
          _colorblindMode = '$value';
        case 'shaderEffectIdx':
          _shaderEffectIdx = asInt(value).clamp(0, _allShaderEffectKinds.length - 1);
        case 'shaderSize':
          _shaderSize = asDouble(value);
        case 'procMode':
          _procMode = asInt(value);
        case 'seed':
          _seed = asInt(value);
        case 'particlePreset':
          _particlePreset = asInt(value);
        case 'particleRate':
          _particleRate = asDouble(value);
        case 'audioDistance':
          _audioDistance = asDouble(value);
        case 'audioDopplerVel':
          _audioDopplerVel = asDouble(value);
        case 'ropeWind':
          _ropeWind = asDouble(value);
        case 'ecsSpeed':
          _ecsSpeed = asDouble(value);
        case 'shapeStroke':
          _shapeStroke = asDouble(value);
        case 'vortexEnabled':
          _vortexEnabled = asBool(value);
        case 'vortexStrength':
          _vortexStrength = asDouble(value);
        case 'bufferWindow':
          _bufferWindow = asDouble(value);
        case 'rtlPreview':
          _rtlPreview = asBool(value);
        case 'netLatencyMs':
          _netLatencyMs = asInt(value);
        case 'netDropPct':
          _netDropPct = asInt(value);
        case 'parallaxLayers':
          _parallaxLayers = asInt(value).clamp(1, 5);
        case 'showTileBitmask':
          _showTileBitmask = asBool(value);
        case 'genreIndex':
          _genreIndex = asInt(value).clamp(0, 6);
          _rebuildScene();
        case 'studioPkgIdx':
          _studioPkgIdx = asInt(value).clamp(0, 3);
          _rebuildScene();
        case 'varScore':
          _varScore = asInt(value).clamp(0, 300);
          _rebuildScene();
        case 'dialogueNode':
          _dialogueNode = '$value';
          _rebuildScene();
        case 'logPaused':
          _logPaused = asBool(value);
        case 'logFilter':
          _logFilter = '$value';
        case 'entityFilter':
          _entityFilter = '$value';
        default:
          ok = false;
      }
    });
    if (ok) ShowcaseAgentBridge.publishDomState(_agentState());
    return ok;
  }

  ShowcaseSceneId _parseInitialScene(String? raw) {
    if (raw == null || raw.isEmpty) return ShowcaseSceneId.ecs;
    for (final id in ShowcaseSceneId.values) {
      if (id.name.toLowerCase() == raw.toLowerCase()) return id;
    }
    return ShowcaseSceneId.ecs;
  }

  void _log(String msg) {
    if (_logPaused) return;
    _eventLog.insert(0, '[t=$_tickCount] $msg');
    if (_eventLog.length > 100) _eventLog.removeLast();
  }

  List<ShowcaseSceneId> get _filteredScenes => [
    for (final s in ShowcaseSceneId.values)
      if (s.matches(_searchQuery, _activeCategory)) s,
  ];

  void _selectScene(ShowcaseSceneId scene) {
    if (_activeScene == scene) return;
    setState(() {
      _activeScene = scene;
      _paused = false;
      _perf.clear();
      _rebuildScene();
      _log('Switched to "${scene.title}" (${scene.packageName})');
    });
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
    _dayNight = null;
    _rbWorld = null;
    _rope = null;
    _ropeLineEntity = null;
    _rayBeamEntity = null;
    _rayHitMarkerEntity = null;
    _raySummaryEntity = null;
    _collisionTextEntity = null;
    _bufDotEntity = null;
    _bufBarEntity = null;
    _bufTextEntity = null;
    _bufLastEntity = null;
    _netPktA = null;
    _netPktB = null;
    _kfDotEntity = null;
    _kfLabelEntity = null;
    _stemDrumBar = null;
    _stemBassBar = null;
    _rayTileMap = null;
    _rbEntities.clear();
    _ropeEntities.clear();
    _parallaxItems.clear();
    _jointRods.clear();
    _tickCount = 0;
    _simTime = 0;
    _collisionCount = 0;

    switch (_activeScene) {
      case ShowcaseSceneId.ecs:
        _buildEcsScene();
      case ShowcaseSceneId.variables:
        _buildVariablesScene();
      case ShowcaseSceneId.hierarchy:
        _buildHierarchyScene();
      case ShowcaseSceneId.replay:
        _buildReplayScene();
      case ShowcaseSceneId.collisions:
        _buildCollisionsScene();
      case ShowcaseSceneId.raycast:
        _buildRaycastScene();
      case ShowcaseSceneId.rigidBodies:
        _buildRigidBodiesScene();
      case ShowcaseSceneId.jointsRope:
        _buildJointsRopeScene();
      case ShowcaseSceneId.procedural:
        _buildProceduralScene();
      case ShowcaseSceneId.rendering:
        _buildRenderingScene();
      case ShowcaseSceneId.camera:
        _buildCameraScene();
      case ShowcaseSceneId.parallax:
        _buildParallaxScene();
      case ShowcaseSceneId.tilemap:
        _buildTilemapScene();
      case ShowcaseSceneId.lighting:
        _buildLightingScene();
      case ShowcaseSceneId.particles:
        _buildParticlesScene();
      case ShowcaseSceneId.postFx:
        _buildPostFxScene();
      case ShowcaseSceneId.shaderEffects:
        _buildShaderEffectsScene();
      case ShowcaseSceneId.inputBuffer:
        _buildInputBufferScene();
      case ShowcaseSceneId.audioSpatial:
        _buildAudioSpatialScene();
      case ShowcaseSceneId.aiBtFsm:
        _buildAiBtFsmScene();
      case ShowcaseSceneId.pathfinding:
        _buildPathfindingScene();
      case ShowcaseSceneId.dialogueI18n:
        _buildDialogueI18nScene();
      case ShowcaseSceneId.databaseSave:
        _buildDatabaseSaveScene();
      case ShowcaseSceneId.networking:
        _buildNetworkingScene();
      case ShowcaseSceneId.gameplayGenres:
        _buildGameplayGenresScene();
      case ShowcaseSceneId.studioTools:
        _buildStudioToolsScene();
      case ShowcaseSceneId.navMeshRvo:
        _buildNavMeshRvoScene();
      case ShowcaseSceneId.extendedJoints:
        _buildExtendedJointsScene();
      case ShowcaseSceneId.curvesParticles:
        _buildCurvesParticlesScene();
      case ShowcaseSceneId.keyframeStemBinary:
        _buildKeyframeStemBinaryScene();
    }
  }

  void _onPostTick(double dt, World world) {
    if (_paused) return;
    _tickCount++;
    _simTime += dt;
    _inputBuffer.update(dt);
    _lastPaintMs = _frameStats.paintMs;
    _perf.record(_lastPaintMs);

    switch (_activeScene) {
      case ShowcaseSceneId.collisions:
        if (_collisionTextEntity != null) {
          _world.getComponent<ztext.Text>(_collisionTextEntity!)?.text =
              'Collisions: $_collisionCount';
        }
      case ShowcaseSceneId.raycast:
        _stepRaycastScene();
      case ShowcaseSceneId.rigidBodies:
        _stepRigidBodiesScene(dt);
      case ShowcaseSceneId.jointsRope:
        _stepRopeScene(dt);
      case ShowcaseSceneId.camera:
        _camera.rotation = _cameraRotationDeg * math.pi / 180;
      case ShowcaseSceneId.lighting:
        _dayNight?.hour = _dayHour;
        _dayNight?.weather = _weather;
      case ShowcaseSceneId.parallax:
        for (final (id, baseX, speed) in _parallaxItems) {
          final wrapped = ((baseX - _simTime * speed) % 920.0 + 920.0) % 920.0 - 60.0;
          _world.getComponent<Position>(id)?.x = wrapped;
        }
      case ShowcaseSceneId.inputBuffer:
        _stepInputBufferScene();
      case ShowcaseSceneId.networking:
        final speed = 1.6 / (0.35 + _netLatencyMs / 90.0);
        final phase = (_simTime * speed) % 1.0;
        final ax = 215.0 + phase * 130.0;
        final bx = 585.0 - phase * 130.0;
        final dropped = ((_simTime * 3).floor() * 37 % 100) < _netDropPct;
        if (_netPktA != null) {
          _world.getComponent<Position>(_netPktA!)?.x = ax;
          _world.getComponent<Shape>(_netPktA!)?.colorArgb =
              dropped ? 0xFFEF5350 : 0xFFFFD54F;
        }
        if (_netPktB != null) {
          _world.getComponent<Position>(_netPktB!)?.x = bx;
          _world.getComponent<Shape>(_netPktB!)?.colorArgb =
              dropped ? 0xFFEF5350 : 0xFF81C784;
        }
      case ShowcaseSceneId.extendedJoints:
        for (final (bob, rod, ax, ay) in _jointRods) {
          final p = _world.getComponent<Position>(bob);
          if (p != null) {
            _world.getComponent<Shape>(rod)?.points = [ax, ay, p.x, p.y];
          }
        }
      case ShowcaseSceneId.keyframeStemBinary:
        final t = (_simTime * 0.55) % 1.0;
        final track = FloatKeyframeTrack(
          const [
            FloatKeyframe(0.0, 0.0, curve: EaseCurve.easeInOutCubic),
            FloatKeyframe(1.0, 100.0),
          ],
          loop: true,
        );
        final v = track.sample(t);
        if (_kfDotEntity != null) {
          _world.setComponent(
            _kfDotEntity!,
            Position(145 + t * 210, 290 - (v / 100.0) * 100),
          );
        }
        if (_kfLabelEntity != null) {
          _world.getComponent<ztext.Text>(_kfLabelEntity!)?.text =
              'EaseInOutCubic(${t.toStringAsFixed(2)}) = ${v.toStringAsFixed(1)}';
        }
        final beatPulse = 0.5 + 0.5 * math.sin(_simTime * 4.0 * math.pi * 0.5);
        final drumH = 18.0 + beatPulse * 34.0;
        final bassH = 22.0 + (1.0 - beatPulse) * 26.0;
        if (_stemDrumBar != null) {
          _world.getComponent<Position>(_stemDrumBar!)?.y = 232 - drumH * 0.5;
          _world.getComponent<Shape>(_stemDrumBar!)?.height = drumH;
        }
        if (_stemBassBar != null) {
          _world.getComponent<Position>(_stemBassBar!)?.y = 232 - bassH * 0.5;
          _world.getComponent<Shape>(_stemBassBar!)?.height = bassH;
        }
      default:
        break;
    }

    if (_tickCount % 6 == 0 && mounted) {
      ShowcaseAgentBridge.publishDomState(_agentState());
      setState(() {});
    }
  }

  // ---------------------------------------------------------------------------
  // Scene builders (procedural, customizable, zero external assets)
  // ---------------------------------------------------------------------------
  void _buildEcsScene() {
    final rng = DeterministicRandom(_seed);
    for (var i = 0; i < 16; i++) {
      final id = _world.spawn();
      _world.setComponent(id, Position(120 + rng.nextDouble() * 560, 120 + rng.nextDouble() * 240));
      _world.setComponent(id, Velocity(rng.nextRange(-90, 90) * _ecsSpeed, rng.nextRange(-70, 70) * _ecsSpeed));
      _world.setComponent(id, Collider(14));
      _world.setComponent(
        id,
        Shape(
          kind: i.isEven ? ShapeKind.circle : ShapeKind.roundedRect,
          width: 28,
          height: 28,
          cornerRadius: 6,
          colorArgb: i.isEven ? 0xFF4FC3F7 : 0xFFFFB74D,
        ),
      );
      _world.setComponent(id, Name('actor_$i'));
    }
    _header('ECS & WORLD STEP', 'Fixed-step Velocity & MovementSystem · speed=${_ecsSpeed.toStringAsFixed(1)}x');
  }

  void _buildVariablesScene() {
    final store = VariableStore([
      VariableDefinition(
        id: 'score',
        name: 'score',
        scope: VariableScope.game,
        type: VariableType.integer,
        defaultValue: 100,
      ),
    ]);
    store.write(const VariableAddress('score'), _varScore);
    final barW = (_varScore.clamp(0, 300) / 300.0) * 500.0;
    final rank = _varScore >= 200
        ? 'GOLD'
        : (_varScore >= 100 ? 'SILVER' : 'BRONZE');
    final rankColor = _varScore >= 200
        ? 0xFFFFD54F
        : (_varScore >= 100 ? 0xFF90CAF9 : 0xFFFF8A65);
    _spawnRect(400, 250, 520, 44, 0xFF1F2A3A);
    if (barW > 1) {
      _spawnRect(150 + barW / 2, 250, barW, 32, rankColor);
    }
    // Threshold marker lines at 100 (SILVER) and 200 (GOLD)
    _spawnShape(317, 250, Shape(kind: ShapeKind.roundedRect, width: 3, height: 52, colorArgb: 0xAAFFFFFF, zIndex: 3));
    _spawnShape(483, 250, Shape(kind: ShapeKind.roundedRect, width: 3, height: 52, colorArgb: 0xAAFFD54F, zIndex: 3));
    _spawnLabel(400, 195, 'game.score = $_varScore  ·  Rank: $rank', 20, rankColor, center: true, screenSpace: false);
    _spawnLabel(317, 294, 'SILVER (100)', 10, 0xFF90CAF9, center: true, screenSpace: false);
    _spawnLabel(483, 294, 'GOLD (200)', 10, 0xFFFFD54F, center: true, screenSpace: false);
    _header('VARIABLES & RULES', 'VariableStore (game / scene / entity scopes) with live rule thresholds');
  }

  void _buildHierarchyScene() {
    final root = _world.spawn();
    _world.setComponent(root, Position(400, 160));
    _world.setComponent(root, Name('RootNode'));
    _world.setComponent(root, EntityTags(['root', 'hierarchy']));
    _world.setComponent(root, Shape(kind: ShapeKind.roundedRect, width: 128, height: 48, cornerRadius: 8, colorArgb: 0xFF5C6BC0, zIndex: 2));
    _spawnLabel(400, 152, 'RootNode', 12, 0xFFFFFFFF, center: true, screenSpace: false);

    for (var i = 0; i < 3; i++) {
      final child = _world.spawn();
      final cx = 220.0 + i * 180;
      _spawnShape(
        0,
        0,
        Shape(
          kind: ShapeKind.ribbon,
          strokeWidth: 2,
          colorArgb: 0xAA78909C,
          points: [400, 184, cx, 278],
          zIndex: 1,
        ),
      );
      _world.setComponent(child, Position(cx, 300));
      _world.setComponent(child, Parent(root));
      _world.setComponent(child, Name('Child_$i'));
      _world.setComponent(child, EntityTags(['child', 'group_${i % 2}']));
      _world.setComponent(child, Shape(kind: ShapeKind.roundedRect, width: 112, height: 44, cornerRadius: 8, colorArgb: 0xFF26A69A, zIndex: 2));
      _spawnLabel(cx, 292, 'Child_$i', 12, 0xFFFFFFFF, center: true, screenSpace: false);
      _spawnLabel(cx, 336, 'tag: group_${i % 2}', 9, 0xFF90CAF9, center: true, screenSpace: false);
    }
    _header('HIERARCHY, TAGS & EVENTS', 'Parent/child tree, Name, EntityTags, EventBus=$_eventCount');
  }

  void _buildReplayScene() {
    final rng = DeterministicRandom(_seed);
    var checksum = 0;
    for (var i = 0; i < 12; i++) {
      final h = 40.0 + rng.nextDouble() * 190;
      checksum = (checksum * 31 + h.round()) & 0xFFFF;
      _spawnRect(140.0 + i * 48, 360 - h / 2, 34, h, 0xFF42A5F5);
    }
    _spawnLabel(
      400,
      392,
      'Deterministic Checksum: 0x${checksum.toRadixString(16).toUpperCase().padLeft(4, '0')}',
      12,
      0xFFFFD54F,
      center: true,
      screenSpace: false,
    );
    _header('DETERMINISTIC REPLAY', 'Seed=$_seed · Same seed always reproduces identical bars & hash');
  }

  void _buildCollisionsScene() {
    _world.events.on<CollisionEvent>((_) => _collisionCount++);
    final rng = DeterministicRandom(_seed);
    for (var i = 0; i < 14; i++) {
      final id = _world.spawn();
      _world.setComponent(id, Position(130 + rng.nextDouble() * 540, 120 + rng.nextDouble() * 240));
      _world.setComponent(id, Velocity(rng.nextRange(-130, 130) * _ecsSpeed, rng.nextRange(-110, 110) * _ecsSpeed));
      _world.setComponent(id, Collider(18, pushable: true));
      _world.setComponent(id, Shape(kind: ShapeKind.circle, width: 36, height: 36, colorArgb: i.isEven ? 0xFF81C784 : 0xFFFF8A65));
    }
    _collisionTextEntity = _world.spawn();
    _world.setComponent(_collisionTextEntity!, Position(770, 26));
    _world.setComponent(
      _collisionTextEntity!,
      ztext.Text(
        'Collisions: $_collisionCount',
        fontSize: 12,
        colorArgb: 0xFFFFD54F,
        screenSpace: true,
        align: ztext.TextAlignment.right,
        zIndex: 100,
      ),
    );
    _header('COLLISION & SPATIAL HASH', 'Elastic circle-circle collisions via CollisionSystem + SpatialHash');
  }

  void _buildRaycastScene() {
    const cols = 10;
    const rows = 6;
    const tileW = 48.0;
    const tileH = 48.0;
    final tiles = List<int>.filled(cols * rows, 0);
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
    for (var r = 1; r <= 4; r++) {
      _spawnRect(200 + 8 * tileW + tileW / 2, 100 + r * tileH + tileH / 2, tileW - 2, tileH - 2, 0xFF455A64);
    }
    for (final (x, y, r, color) in [
      (310.0, 240.0, 22.0, 0xFF4FC3F7),
      (430.0, 240.0, 26.0, 0xFFFFB74D),
    ]) {
      final id = _world.spawn();
      _world.setComponent(id, Position(x, y));
      _world.setComponent(id, Collider(r));
      _world.setComponent(id, Shape(kind: ShapeKind.circle, width: r * 2, height: r * 2, colorArgb: color));
    }
    // Ray beam origin & visual ribbon + hit marker.
    final beam = _world.spawn();
    _world.setComponent(beam, Position(110, 240));
    _world.setComponent(
      beam,
      Shape(
        kind: ShapeKind.ribbon,
        strokeWidth: 3,
        colorArgb: 0xFFFF5252,
        points: const [0, 0, 500, 0],
        zIndex: 5,
      ),
    );
    _rayBeamEntity = beam;

    final marker = _world.spawn();
    _world.setComponent(marker, Position(110, 240));
    _world.setComponent(
      marker,
      Shape(
        kind: ShapeKind.ring,
        width: 16,
        height: 16,
        strokeWidth: 3,
        colorArgb: 0xFFFFEB3B,
        zIndex: 6,
      ),
    );
    _rayHitMarkerEntity = marker;
    _raySummaryEntity = _world.spawn();
    _world.setComponent(_raySummaryEntity!, Position(400, 420));
    _world.setComponent(
      _raySummaryEntity!,
      ztext.Text(
        _lastRaycastSummary,
        fontSize: 12,
        colorArgb: 0xFFFFD54F,
        screenSpace: true,
        align: ztext.TextAlignment.center,
        zIndex: 100,
      ),
    );
    _header('RAYCAST & HIT NORMALS', 'raycastTileMap + raycastEntitiesAll + raycastAabb + queryCircle');
  }

  void _stepRaycastScene() {
    final rad = _rayAngleDeg * math.pi / 180;
    const fromX = 110.0;
    const fromY = 240.0;
    final toX = fromX + math.cos(rad) * 580;
    final toY = fromY + math.sin(rad) * 580;
    final hits = raycastEntitiesAll(_world, fromX: fromX, fromY: fromY, toX: toX, toY: toY);
    final tileHit = _rayTileMap == null
        ? null
        : raycastTileMap(_rayTileMap!, Position(200, 100), fromX, fromY, toX, toY);
    final aabbHit = raycastAabb(
      fromX: fromX,
      fromY: fromY,
      toX: toX,
      toY: toY,
      minX: 584,
      minY: 148,
      maxX: 632,
      maxY: 340,
    );
    final overlaps = queryCircle(_world, cx: 360, cy: 240, radius: 65);
    final aabbOverlaps = queryAabb(
      _world,
      minX: 260,
      minY: 190,
      maxX: 480,
      maxY: 290,
    );
    final endHit = tileHit ?? aabbHit;
    final endX = endHit?.x ?? toX;
    final endY = endHit?.y ?? toY;
    if (_rayBeamEntity != null) {
      _world.getComponent<Shape>(_rayBeamEntity!)?.points = [
        0,
        0,
        endX - fromX,
        endY - fromY,
      ];
    }
    if (_rayHitMarkerEntity != null) {
      _world.setComponent(_rayHitMarkerEntity!, Position(endX, endY));
    }
    final n = endHit == null
        ? 'none'
        : '(${endHit.normalX.toStringAsFixed(1)}, ${endHit.normalY.toStringAsFixed(1)})';
    _lastRaycastSummary = 'hits=${hits.length}, circ=${overlaps.length}, box=${aabbOverlaps.length}, N=$n';
    if (_raySummaryEntity != null) {
      _world.getComponent<ztext.Text>(_raySummaryEntity!)?.text = _lastRaycastSummary;
    }
  }

  void _buildRigidBodiesScene() {
    final rb = RigidBodyWorld2D(
      leftBound: 60,
      rightBound: 740,
      topBound: 80,
      bottomBound: 420,
      wallRestitution: 0.86,
      forces: [
        GravityForce(gx: 0, gy: 240),
        if (_vortexEnabled)
          VortexForce(
            centerX: 400,
            centerY: 250,
            radius: 220,
            pullStrength: _vortexStrength,
            swirlStrength: _vortexStrength * 0.8,
          ),
      ],
    );
    for (var i = 0; i < 6; i++) {
      final body = RigidBody2D(
        x: 150.0 + i * 85,
        y: 120.0 + (i.isEven ? 0 : 45),
        vx: i.isEven ? 110 : -90,
        radius: 18,
        restitution: 0.85,
      );
      rb.add(body);
      final e = _world.spawn();
      _world.setComponent(e, Position(body.x, body.y));
      _world.setComponent(e, Shape(kind: ShapeKind.circle, width: 36, height: 36, colorArgb: 0xFF81C784));
      _rbEntities.add(e);
    }
    _rbWorld = rb;
    _header('RIGIDBODYWORLD2D & FORCES', 'Disc rigid bodies + GravityForce + VortexForce + explosion');
  }

  void _stepRigidBodiesScene(double dt) {
    final rb = _rbWorld;
    if (rb == null) return;
    rb.step(dt, time: _simTime);
    for (var i = 0; i < rb.bodies.length && i < _rbEntities.length; i++) {
      final b = rb.bodies[i];
      _world.setComponent(_rbEntities[i], Position(b.x, b.y));
    }
  }

  void _buildJointsRopeScene() {
    final rope = VerletRope(
      nodeCount: 16,
      segmentLength: 16,
      forces: [
        GravityForce(gx: 0, gy: 280),
        WindForce(baseX: _ropeWind, baseY: 0, gustStrength: _ropeWind * 0.6, frequency: 1.5),
      ],
    );
    for (var i = 0; i < rope.nodeCount; i++) {
      final x = 400.0;
      final y = 110.0 + i * rope.segmentLength;
      rope.xs[i] = x;
      rope.ys[i] = y;
      rope.oldXs[i] = x;
      rope.oldYs[i] = y;
    }
    _rope = rope;
    final lineEntity = _world.spawn();
    _world.setComponent(lineEntity, Position(0, 0));
    _world.setComponent(
      lineEntity,
      Shape(
        kind: ShapeKind.ribbon,
        strokeWidth: 4,
        colorArgb: 0xCC4DD0E1,
        points: [for (var i = 0; i < rope.nodeCount; i++) ...[rope.xs[i], rope.ys[i]]],
        zIndex: -1,
      ),
    );
    _ropeLineEntity = lineEntity;
    for (var i = 0; i < rope.nodeCount; i++) {
      final e = _world.spawn();
      _world.setComponent(e, Position(rope.xs[i], rope.ys[i]));
      _world.setComponent(
        e,
        Shape(
          kind: ShapeKind.circle,
          width: i == 0 ? 16 : 12,
          height: i == 0 ? 16 : 12,
          colorArgb: i == 0 ? 0xFFFFD54F : 0xFF4DD0E1,
        ),
      );
      _ropeEntities.add(e);
    }
    _header('VERLET ROPE & JOINTS', 'SoA Float64List VerletRope · wind=${_ropeWind.toInt()}');
  }

  void _stepRopeScene(double dt) {
    final rope = _rope;
    if (rope == null) return;
    final swayX = 400.0 + math.sin(_simTime * 1.4) * 90;
    rope.step(dt, anchorX: 400, anchorY: 110, headX: swayX, headY: 320, time: _simTime);
    for (var i = 0; i < rope.nodeCount && i < _ropeEntities.length; i++) {
      _world.setComponent(_ropeEntities[i], Position(rope.xs[i], rope.ys[i]));
    }
    if (_ropeLineEntity != null) {
      _world.getComponent<Shape>(_ropeLineEntity!)?.points = [
        for (var i = 0; i < rope.nodeCount; i++) ...[rope.xs[i], rope.ys[i]],
      ];
    }
  }

  void _buildProceduralScene() {
    const cols = 25;
    const rows = 15;
    const cellW = 24.0;
    const cellH = 22.0;
    Map<int, int> tiles;
    String name;
    if (_procMode == 0) {
      name = 'MazeGenerator';
      tiles = MazeGenerator(seed: _seed).generate(cols, rows);
    } else if (_procMode == 1) {
      name = 'ValueNoise2D.fbm';
      final noise = ValueNoise2D(seed: _seed);
      tiles = {
        for (var y = 0; y < rows; y++)
          for (var x = 0; x < cols; x++)
            y * cols + x: noise.fbm(x * 0.22, y * 0.22, octaves: 4) > 0.52 ? 2 : 1,
      };
    } else if (_procMode == 2) {
      name = 'BSPGenerator';
      tiles = BSPGenerator(seed: _seed).generate(cols, rows);
    } else if (_procMode == 3) {
      name = 'CellularAutomata';
      final ca = CellularAutomataGenerator(seed: _seed).generate(cols, rows);
      tiles = {for (var i = 0; i < ca.length; i++) i: ca[i]};
    } else if (_procMode == 4) {
      name = 'PerlinNoise2D.fbm';
      final perlin = PerlinNoise2D(seed: _seed);
      tiles = {
        for (var y = 0; y < rows; y++)
          for (var x = 0; x < cols; x++)
            y * cols + x: perlin.fbm(x * 0.2, y * 0.2, octaves: 4) > 0.5 ? 2 : 1,
      };
    } else if (_procMode == 5) {
      final pts = PoissonDiscSampler(seed: _seed).sample(
        width: 580,
        height: 310,
        minDistance: 46,
      );
      _spawnRect(400, 250, 600, 330, 0xFF1A2230);
      for (final p in pts) {
        final id = _world.spawn();
        _world.setComponent(id, Position(110 + p.$1, 95 + p.$2));
        _world.setComponent(
          id,
          Shape(kind: ShapeKind.circle, width: 12, height: 12, colorArgb: 0xFFFFD54F),
        );
      }
      _header('PROCEDURAL GEN · PoissonDiscSampler', 'Seed=$_seed · ${pts.length} evenly spaced points');
      return;
    } else if (_procMode == 6) {
      name = 'DrunkardWalk';
      tiles = DrunkardWalkGenerator(seed: _seed).generate(cols, rows);
    } else {
      final cells = VoronoiCells2D(seed: _seed).generate(cols, rows, seedCount: 8);
      const colors = [
        0xFF5C6BC0, 0xFF26A69A, 0xFFFFCA28, 0xFFEF5350,
        0xFFAB47BC, 0xFF42A5F5, 0xFF66BB6A, 0xFFFF8A65,
      ];
      for (var y = 0; y < rows; y++) {
        for (var x = 0; x < cols; x++) {
          final id = cells[y * cols + x];
          _spawnRect(100 + x * cellW + cellW / 2, 85 + y * cellH + cellH / 2, cellW - 1.5, cellH - 1.5, colors[id % colors.length]);
        }
      }
      _header('PROCEDURAL GEN · VoronoiCells2D', 'Seed=$_seed · 8 Voronoi regions across $cols×$rows');
      return;
    }
    for (var y = 0; y < rows; y++) {
      for (var x = 0; x < cols; x++) {
        final t = tiles[y * cols + x] ?? 2;
        _spawnRect(100 + x * cellW + cellW / 2, 85 + y * cellH + cellH / 2, cellW - 1.5, cellH - 1.5, t == 2 ? 0xFF2B3447 : 0xFF7CB342);
      }
    }
    _header('PROCEDURAL GEN · $name', 'Seed=$_seed · Deterministic $cols×$rows grid');
  }

  void _buildRenderingScene() {
    final ys = [150.0, 200.0, 250.0, 300.0, 350.0];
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
        ),
      );
    }
    final ring = _world.spawn();
    _world.setComponent(ring, Position(130, 240));
    _world.setComponent(ring, Shape(kind: ShapeKind.ring, width: 76, height: 76, strokeWidth: _shapeStroke, colorArgb: 0xFF4DD0E1));
    final ribbon = _world.spawn();
    _world.setComponent(ribbon, Position(120, 385));
    _world.setComponent(
      ribbon,
      Shape(kind: ShapeKind.ribbon, strokeWidth: _shapeStroke, colorArgb: 0xFFFF8A65, points: const [0, 0, 120, -35, 260, 20, 420, -25, 560, 0]),
    );
    final hex = _world.spawn();
    _world.setComponent(hex, Position(670, 240));
    _world.setComponent(
      hex,
      Shape(
        kind: ShapeKind.polygon,
        colorArgb: 0xFF66BB6A,
        points: const [
          0, -38,
          34, -19,
          34, 19,
          0, 38,
          -34, 19,
          -34, -19,
        ],
      ),
    );
    _header('SPRITES, SHAPES & Y-SORT', 'ySort=$_ySort · stroke=${_shapeStroke.toInt()}px · polygon hex');
  }

  void _buildCameraScene() {
    for (var gx = 120.0; gx <= 680; gx += 80) {
      for (var gy = 100.0; gy <= 380; gy += 70) {
        _spawnRect(gx, gy, 56, 46, ((gx + gy).toInt() ~/ 70).isEven ? 0xFF28354A : 0xFF394D6A);
      }
    }
    // Crosshair axes & compass markers so rotation/zoom are immediately legible
    _spawnShape(0, 0, Shape(kind: ShapeKind.ribbon, strokeWidth: 2, colorArgb: 0x66FFFFFF, points: const [120, 240, 680, 240]));
    _spawnShape(0, 0, Shape(kind: ShapeKind.ribbon, strokeWidth: 2, colorArgb: 0x66FFFFFF, points: const [400, 90, 400, 390]));
    _spawnRect(400, 240, 24, 24, 0xFFFFD54F);
    _spawnLabel(400, 82, 'N', 12, 0xFFFFD54F, center: true, screenSpace: false);
    _spawnLabel(400, 398, 'S', 12, 0xFF90CAF9, center: true, screenSpace: false);
    _spawnLabel(698, 240, 'E', 12, 0xFF81C784, center: true, screenSpace: false);
    _spawnLabel(102, 240, 'W', 12, 0xFFEF5350, center: true, screenSpace: false);
    _header('CAMERA, RIG & ROTATION', 'Use Controls tab for rotation, zoom & shake()');
  }

  void _buildParallaxScene() {
    const layerColors = [0xFF1A2436, 0xFF23324A, 0xFF2D4363, 0xFF39567D, 0xFF476B99];
    for (var layer = 0; layer < _parallaxLayers; layer++) {
      final speed = 18.0 + layer * 26.0;
      for (var i = 0; i < 7; i++) {
        final baseX = i * 135.0;
        final id = _world.spawn();
        _world.setComponent(id, Position(baseX, 375.0 - layer * 56));
        _world.setComponent(
          id,
          Shape(
            kind: ShapeKind.roundedRect,
            width: 96.0 - layer * 8,
            height: 60.0 + layer * 10,
            cornerRadius: 6,
            colorArgb: layerColors[layer % layerColors.length],
            zIndex: layer,
          ),
        );
        _parallaxItems.add((id, baseX, speed));
      }
    }
    _header('PARALLAX & VIEWPORT', 'Live multi-layer scrolling · $_parallaxLayers depth layers');
  }

  void _buildTilemapScene() {
    const cols = 12;
    const rows = 6;
    final wall = <int>{};
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        final isWall = r == 0 || r == rows - 1 || c == 0 || c == cols - 1 || (r == 3 && c > 2 && c < 8);
        if (isWall) wall.add(r * cols + c);
      }
    }
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        final idx = r * cols + c;
        if (!wall.contains(idx)) continue;
        final x = 112.0 + c * 48;
        final y = 115.0 + r * 48;
        _spawnRect(x, y, 45, 45, 0xFF455A64);
        if (_showTileBitmask) {
          var mask = 0;
          if (wall.contains((r - 1) * cols + c)) mask |= 1;
          if (wall.contains(r * cols + c + 1)) mask |= 2;
          if (wall.contains((r + 1) * cols + c)) mask |= 4;
          if (wall.contains(r * cols + c - 1)) mask |= 8;
          _spawnLabel(x, y - 7, '$mask', 10, 0xFFFFD54F, center: true, screenSpace: false);
        }
      }
    }
    _header('TILEMAP & AUTOTILE', '4-bit orthogonal neighbor bitmask (show=$_showTileBitmask)');
  }

  void _buildLightingScene() {
    _dayNight = DayNightCycle(hour: _dayHour, dayLengthSeconds: 0, weather: _weather);
    _spawnRect(400, 240, 720, 340, 0xFF263238);
    for (var x = 140.0; x <= 660; x += 130) {
      _spawnRect(x, 240, 44, 140, 0xFF546E7A);
    }
    final t1 = _world.spawn();
    _world.setComponent(t1, Position(220, 210));
    _world.setComponent(t1, Light2D(radius: 220, intensity: 1.0, colorArgb: 0xCCFF9800, flickerSpeed: 6, flickerAmount: 0.25));
    final t2 = _world.spawn();
    _world.setComponent(t2, Position(580, 250));
    _world.setComponent(t2, Light2D(radius: 240, intensity: 1.0, colorArgb: 0xCC4FC3F7, coneAngle: math.pi / 2.2, coneDirection: math.pi));
    _header('LIGHTING & DAY/NIGHT', 'Light2D point/cone/flicker + DayNightCycle (${_dayHour.toStringAsFixed(1)}h, ${_weather.name})');
  }

  void _buildParticlesScene() {
    final e = _world.spawn();
    _world.setComponent(e, Position(400, 270));
    final emitter = switch (_particlePreset) {
      0 => ParticlePresets.smoke(colorArgb: 0xFFFFD54F)..rate = _particleRate,
      1 => ParticlePresets.explosion(colorArgb: 0xFFFF7043),
      2 => ParticlePresets.sparks(colorArgb: 0xFF4FC3F7),
      _ => ParticlePresets.dust(colorArgb: 0xFFB0BEC5)..rate = _particleRate,
    };
    _world.setComponent(e, emitter);
    _header('PARTICLES & PRESETS', 'CPU ECS ParticleEmitter (smoke / explosion / sparks / dust)');
  }

  void _buildPostFxScene() {
    final palette = [0xFFEF5350, 0xFFFFCA28, 0xFF66BB6A, 0xFF42A5F5, 0xFFAB47BC];
    for (var i = 0; i < 5; i++) {
      _spawnRect(140.0 + i * 130, 245, 100, 170, palette[i]);
    }
    _spawnShape(400, 245, Shape(kind: ShapeKind.circle, width: 84, height: 84, colorArgb: 0xFFFFFFFF, zIndex: 2));
    _spawnShape(400, 245, Shape(kind: ShapeKind.ring, width: 112, height: 112, strokeWidth: 4, colorArgb: 0xFFFFEE58, zIndex: 2));
    _spawnLabel(400, 365, 'Preset: ${["Off", "Grade + CRT Scan", "Shader CRT", "Bloom"][_postFxPreset.clamp(0, 3)]} · Colorblind: $_colorblindMode', 12, 0xFFE0E0E0, center: true, screenSpace: false);
    _header('POST-FX & COLORBLIND', 'PostProcessed + ShaderPostFx + colorblindFiltered($_colorblindMode)');
  }

  void _buildShaderEffectsScene() {
    final kind = _allShaderEffectKinds[_shaderEffectIdx % _allShaderEffectKinds.length];
    final e = _world.spawn();
    _world.setComponent(e, Position(400, 250));
    _world.setComponent(e, ShaderEffect(kind: kind, width: _shaderSize, height: _shaderSize));
    _header('PROCEDURAL SHADEREFFECT · $kind', '${_shaderEffectIdx + 1}/${_allShaderEffectKinds.length} built-in .frag effects');
  }

  void _buildInputBufferScene() {
    final rem = _inputBuffer.remainingSeconds('jump');
    final frac = (_bufferWindow > 0 ? (rem / _bufferWindow) : 0.0).clamp(0.0, 1.0);
    _spawnRect(400, 240, 560, 160, 0xFF1F2A3A);
    _bufDotEntity = _spawnShape(200, 215, Shape(kind: ShapeKind.circle, width: 38, height: 38, colorArgb: frac > 0 ? 0xFF4CAF50 : 0xFF37474F, zIndex: 2));
    _spawnLabel(200, 215, 'JMP', 10, 0xFFFFFFFF, center: true, screenSpace: false);
    // Live decay progress bar
    _spawnRect(440, 215, 320, 18, 0xFF263238);
    final w = math.max(0.0, 320.0 * frac);
    _bufBarEntity = _spawnShape(280 + w * 0.5, 215, Shape(kind: ShapeKind.roundedRect, width: w, height: 18, cornerRadius: 4, colorArgb: 0xFF66BB6A, zIndex: 2));
    _bufTextEntity = _world.spawn();
    _world.setComponent(_bufTextEntity!, Position(440, 246));
    _world.setComponent(_bufTextEntity!, ztext.Text('Buffer remaining: ${rem.toStringAsFixed(2)}s / ${_bufferWindow.toStringAsFixed(2)}s', fontSize: 12, colorArgb: 0xFFFFFFFF, screenSpace: false, align: ztext.TextAlignment.center, zIndex: 100));
    _bufLastEntity = _world.spawn();
    _world.setComponent(_bufLastEntity!, Position(400, 282));
    _world.setComponent(_bufLastEntity!, ztext.Text('Last consume: $_lastConsumed', fontSize: 12, colorArgb: 0xFF81C784, screenSpace: false, align: ztext.TextAlignment.center, zIndex: 100));
    _header('INPUT & INPUTBUFFER', 'Live decaying action buffer, InputContexts & GamepadController');
  }

  void _stepInputBufferScene() {
    final rem = _inputBuffer.remainingSeconds('jump');
    final frac = (_bufferWindow > 0 ? (rem / _bufferWindow) : 0.0).clamp(0.0, 1.0);
    if (_bufDotEntity != null) {
      _world.getComponent<Shape>(_bufDotEntity!)?.colorArgb =
          frac > 0 ? 0xFF4CAF50 : 0xFF37474F;
    }
    if (_bufBarEntity != null) {
      final w = math.max(0.0, 320.0 * frac);
      _world.getComponent<Position>(_bufBarEntity!)?.x = 280 + w * 0.5;
      _world.getComponent<Shape>(_bufBarEntity!)?.width = w;
    }
    if (_bufTextEntity != null) {
      _world.getComponent<ztext.Text>(_bufTextEntity!)?.text =
          'Buffer remaining: ${rem.toStringAsFixed(2)}s / ${_bufferWindow.toStringAsFixed(2)}s';
    }
    if (_bufLastEntity != null) {
      _world.getComponent<ztext.Text>(_bufLastEntity!)?.text =
          'Last consume: $_lastConsumed';
    }
  }

  void _buildAudioSpatialScene() {
    final params = calculateSpatialAudioParams(
      sourceX: _audioDistance,
      sourceY: 0,
      listenerX: 0,
      listenerY: 0,
      sourceVelocityX: _audioDopplerVel,
      config: const SpatialAudioConfig(maxDistance: 400, enableDoppler: true),
    );
    const lx = 240.0;
    const ly = 250.0;
    final sx = lx + (_audioDistance / 400.0) * 320.0;
    // Reverb zone ring
    _spawnShape(lx, ly, Shape(kind: ShapeKind.ring, width: 280, height: 280, strokeWidth: 2, colorArgb: 0x5526A69A));
    // Distance line
    _spawnShape(
      0,
      0,
      Shape(
        kind: ShapeKind.ribbon,
        strokeWidth: 2,
        dashLength: 6,
        gapLength: 5,
        colorArgb: 0xAAFFFFFF,
        points: [lx, ly, sx, ly],
      ),
    );
    // Listener & Sound Source
    _spawnShape(lx, ly, Shape(kind: ShapeKind.circle, width: 28, height: 28, colorArgb: 0xFF4FC3F7));
    _spawnLabel(lx, ly + 30, 'LISTENER', 10, 0xFF4FC3F7, center: true, screenSpace: false);
    _spawnShape(sx, ly, Shape(kind: ShapeKind.circle, width: 26, height: 26, colorArgb: 0xFFFFB74D));
    _spawnShape(sx, ly, Shape(kind: ShapeKind.ring, width: 46 + (params.volume * 30), height: 46 + (params.volume * 30), strokeWidth: 2, colorArgb: 0x88FFB74D));
    _spawnLabel(sx, ly + 30, 'SOURCE (${_audioDistance.round()})', 10, 0xFFFFB74D, center: true, screenSpace: false);
    // Stereo pan indicator bar
    _spawnRect(400, 355, 280, 10, 0xFF263238);
    _spawnShape(400 + params.balance * 130, 355, Shape(kind: ShapeKind.circle, width: 16, height: 16, colorArgb: 0xFFFFD54F));
    _spawnLabel(400, 378, 'vol=${params.volume.toStringAsFixed(2)}   pan=${params.balance.toStringAsFixed(2)}   pitch=${params.dopplerShift.toStringAsFixed(2)}', 12, 0xFFFFFFFF, center: true, screenSpace: false);
    _header('AUDIO & REVERB ZONES', 'Spatial attenuation, stereo pan, Doppler pitch & ReverbZone');
  }

  void _buildAiBtFsmScene() {
    // Root selector node
    const rootX = 400.0;
    const rootY = 165.0;
    const childY = 260.0;
    const labels = ['Patrol', 'Chase', 'Guard', 'Flee'];
    const fsmStates = ['IDLE', 'PATROL', 'ALERT', 'CHASE'];
    final firstChoice = _lastBtOrder.split(' -> ').first;
    for (var i = 0; i < 4; i++) {
      final cx = 190.0 + i * 140.0;
      final active = firstChoice == labels[i];
      _spawnShape(
        0,
        0,
        Shape(
          kind: ShapeKind.ribbon,
          strokeWidth: active ? 3 : 2,
          colorArgb: active ? 0xFFFFD54F : 0xAA4FC3F7,
          points: [rootX, rootY, cx, childY],
        ),
      );
      _spawnRect(cx, childY, 96, 40, active ? 0xFF2E7D32 : 0xFF1F2A3A);
      _spawnLabel(cx, childY, labels[i], 11, 0xFFFFFFFF, center: true, screenSpace: false);
    }
    _spawnRect(rootX, rootY, 176, 42, 0xFF00695C);
    _spawnLabel(rootX, rootY, 'BTRandomSelector', 11, 0xFFFFFFFF, center: true, screenSpace: false);
    _spawnLabel(400, 314, 'BT Order: $_lastBtOrder   (seed=$_seed)', 12, 0xFF4FC3F7, center: true, screenSpace: false);
    // FSM state strip
    for (var i = 0; i < fsmStates.length; i++) {
      final fx = 220.0 + i * 120.0;
      final cur = i == _fsmStateIdx;
      _spawnRect(fx, 368, 96, 30, cur ? 0xFF5C6BC0 : 0xFF161D29);
      _spawnLabel(fx, 368, fsmStates[i], 10, cur ? 0xFFFFFFFF : 0xFF90A4AE, center: true, screenSpace: false);
    }
    _header('BEHAVIOR TREES & FSM', 'Deterministic BT shuffle, StateMachine (${fsmStates[_fsmStateIdx]}) & Steering');
  }

  void _buildPathfindingScene() {
    const cols = 8;
    const rows = 6;
    final nav = GridNavigator(
      cols: cols,
      rows: rows,
      terrainCost: (c, r) => _blockedCells.contains(r * cols + c) ? null : 1,
    );
    final path =
        nav.findPath(GridPosition(0, 0), GridPosition(cols - 1, rows - 1)) ??
        const <GridPosition>[];
    final pathSet = {for (final p in path) p.row * cols + p.col};
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        final idx = r * cols + c;
        final x = 180.0 + c * 62;
        final y = 110.0 + r * 54;
        final isStart = r == 0 && c == 0;
        final isGoal = r == rows - 1 && c == cols - 1;
        final color = isStart
            ? 0xFF2196F3
            : isGoal
                ? 0xFFFFB74D
                : _blockedCells.contains(idx)
                    ? 0xFF37474F
                    : pathSet.contains(idx)
                        ? 0xFF66BB6A
                        : 0xFF1F2A3A;
        _spawnRect(x, y, 56, 48, color);
        if (isStart) _spawnLabel(x, y, 'S', 14, 0xFFFFFFFF, center: true, screenSpace: false);
        if (isGoal) _spawnLabel(x, y, 'G', 14, 0xFF10151D, center: true, screenSpace: false);
      }
    }
    _header('PATHFINDING & FLOW FIELDS', 'GridNavigator A* path (${path.length} steps) across $cols×$rows grid');
  }

  void _buildDialogueI18nScene() {
    final copy = switch ((_dialogueNode, _rtlPreview)) {
      ('quest', true) => 'ماموریت: سه بلور باستانی را در دروازهٔ شمال پیدا کن.',
      ('quest', false) => 'Quest: Find three ancient crystals beyond the North Gate.',
      ('lore', true) => 'زروان یک موتور دوبعدی شبیه‌سازی‌محور با هستهٔ خالص Dart است.',
      ('lore', false) => 'ZARVAN is a simulation-first 2D engine with a pure-Dart core.',
      (_, true) => 'سلام! به نمایشگاه زروان خوش آمدید.',
      _ => 'Hello! Welcome to the ZARVAN Showcase.',
    };
    _spawnRect(400, 240, 640, 148, 0xFF1F2A3A);
    _spawnLabel(400, 204, 'Node: $_dialogueNode  ·  Locale: ${_rtlPreview ? "fa (RTL)" : "en (LTR)"}', 13, 0xFFC8A66A, center: true, screenSpace: false);
    _spawnLabel(400, 248, copy, 16, 0xFFFFFFFF, center: true, screenSpace: false);
    _spawnLabel(400, 286, 'Choices: [Welcome]  [Quest]  [Lore]', 11, 0xFF90CAF9, center: true, screenSpace: false);
    _header('DIALOGUE, I18N & RTL', 'Branching JSON dialogue graph + 33+ locale configs including RTL');
  }

  void _buildDatabaseSaveScene() {
    final shown = _dbRecords.clamp(1, 6);
    for (var i = 0; i < shown; i++) {
      final y = 165.0 + i * 32.0;
      _spawnRect(400, y, 520, 24, i.isEven ? 0xFF1F2A3A : 0xFF263238);
      _spawnLabel(180, y, 'doc_${i + 1}', 10, 0xFFFFD54F, screenSpace: false);
      _spawnLabel(380, y, 'sha256: verified  ·  entities=${_world.entities.count}', 10, 0xFF90CAF9, screenSpace: false);
    }
    _spawnLabel(400, 370, 'Records: $_dbRecords · Use JSON tab to inspect snapshot', 11, 0xFFE0E0E0, center: true, screenSpace: false);
    _header('PERSISTENCE, DB & OPS', 'Pure-Dart Database, atomic saves, SHA-256 checksum & 23 ops groups');
  }

  void _buildNetworkingScene() {
    // Connecting network lines
    _spawnShape(
      0,
      0,
      Shape(
        kind: ShapeKind.ribbon,
        strokeWidth: 2,
        dashLength: 6,
        gapLength: 4,
        colorArgb: 0xAA64B5F6,
        points: const [160, 250, 400, 250, 640, 250],
      ),
    );
    _netPktA = _spawnShape(280, 250, Shape(kind: ShapeKind.circle, width: 12, height: 12, colorArgb: 0xFFFFD54F, zIndex: 2));
    _netPktB = _spawnShape(520, 250, Shape(kind: ShapeKind.circle, width: 12, height: 12, colorArgb: 0xFF81C784, zIndex: 2));
    _spawnRect(160, 250, 110, 56, 0xFF5C6BC0);
    _spawnLabel(160, 250, 'CLIENT A', 11, 0xFFFFFFFF, center: true, screenSpace: false);
    _spawnRect(400, 250, 120, 64, 0xFF26A69A);
    _spawnLabel(400, 250, 'HOST', 12, 0xFFFFFFFF, center: true, screenSpace: false);
    _spawnRect(640, 250, 110, 56, 0xFF5C6BC0);
    _spawnLabel(640, 250, 'CLIENT B', 11, 0xFFFFFFFF, center: true, screenSpace: false);
    _spawnLabel(400, 326, 'RTT: ${_netLatencyMs * 2}ms · Drop: $_netDropPct% · Rollback ticks=32', 12, 0xFFFFD54F, center: true, screenSpace: false);
    _header('NETWORKING & ROLLBACK', 'LoopbackLink, UDP, WebSocket, InterestFilter, PositionHistory');
  }

  void _buildGameplayGenresScene() {
    const genres = [
      ('Platformer', 'Gravity, slopes, one-way/moving platforms, coyote time, dash, parry, boss'),
      ('Strategy', 'Turn/RTS orders, fog of war, grid nav, flow fields, economy, tactical AI'),
      ('Idle', 'Offline earnings, prestige, research/talent tree, challenges, season pass'),
      ('Quiz', 'Question bank, distractors, scoring, progress, runs, themes'),
      ('Match-3', 'Horizontal/vertical runs & intersection merging'),
      ('Factory Puzzle', 'Conveyors, route switches, timed recipes, surges, upgrades'),
      ('Achievements', 'Declarative JSON catalogs, all/any rules, unlock streams'),
    ];
    final g = genres[_genreIndex % genres.length];
    _spawnRect(400, 245, 640, 150, 0xFF1F2A3A);
    _spawnLabel(400, 214, g.$1, 22, 0xFFFFD54F, center: true, screenSpace: false);
    _spawnLabel(400, 258, g.$2, 12, 0xFFFFFFFF, center: true, screenSpace: false);
    _header('GAMEPLAY GENRES (zarvan_gameplay)', '${_genreIndex + 1}/${genres.length} built-in feature modules');
  }

  EntityId _spawnShape(double x, double y, Shape shape) {
    final e = _world.spawn();
    _world.componentsOf<Position>().set(e, Position(x, y));
    _world.componentsOf<Shape>().set(e, shape);
    return e;
  }

  void _buildNavMeshRvoScene() {
    final blockCenter = _blockedCells.contains(99);
    final mesh = NavMesh2D([
      NavPolygon2D(
        id: 0,
        vertices: const [(80, 180), (260, 180), (260, 320), (80, 320)],
        neighbors: [1, 2],
      ),
      NavPolygon2D(
        id: 1,
        vertices: const [(260, 180), (520, 180), (520, 320), (260, 320)],
        neighbors: [0, 3],
        blocked: blockCenter,
      ),
      NavPolygon2D(
        id: 2,
        vertices: const [(260, 80), (520, 80), (520, 180), (260, 180)],
        neighbors: [0, 3],
      ),
      NavPolygon2D(
        id: 3,
        vertices: const [(520, 180), (720, 180), (720, 320), (520, 320)],
        neighbors: [1, 2],
      ),
    ]);
    for (final p in mesh.polygons) {
      final (cx, cy) = p.centroid;
      final w = p.id == 1 || p.id == 2 ? 256.0 : 180.0;
      final h = p.id == 2 ? 96.0 : 136.0;
      _spawnRect(cx, cy, w, h, p.blocked ? 0xFF5D2121 : 0xFF1F2A3A);
      _spawnLabel(cx, cy, p.blocked ? 'BLOCKED' : 'Poly ${p.id}', 11, 0xFFE0E0E0, center: true, screenSpace: false);
    }
    final path = mesh.findPath(fromX: 120, fromY: 250, toX: 680, toY: 250);
    if (path.length >= 2) {
      _spawnShape(
        0,
        0,
        Shape(
          kind: ShapeKind.ribbon,
          strokeWidth: 3,
          colorArgb: 0xAA4CAF50,
          points: [for (final (px, py) in path) ...[px, py]],
          zIndex: 2,
        ),
      );
    }
    for (final (px, py) in path) {
      _spawnShape(px, py, Shape(kind: ShapeKind.circle, width: 12, height: 12, colorArgb: 0xFF4CAF50, zIndex: 3));
    }
    final a = const RvoAgent(x: 340, y: 250, vx: 60, vy: 0, radius: 12);
    final b = const RvoAgent(x: 420, y: 250, vx: -60, vy: 0, radius: 12);
    final (rvx, rvy) = computeRvoVelocity(agent: a, neighbors: [b], preferredVx: 60, preferredVy: 0);
    _spawnShape(a.x, a.y, Shape(kind: ShapeKind.circle, width: 22, height: 22, colorArgb: 0xFF2196F3, zIndex: 3));
    _spawnShape(0, 0, Shape(kind: ShapeKind.ribbon, strokeWidth: 2.5, colorArgb: 0xFF4FC3F7, points: [a.x, a.y, a.x + rvx * 0.9, a.y + rvy * 0.9], zIndex: 3));
    _spawnShape(b.x, b.y, Shape(kind: ShapeKind.circle, width: 22, height: 22, colorArgb: 0xFFFF7043, zIndex: 3));
    _header(
      'NAVMESH2D & RVO (P2)',
      'Path nodes: ${path.length} · center=${blockCenter ? "blocked" : "open"} · RVO v=(${rvx.toStringAsFixed(1)}, ${rvy.toStringAsFixed(1)})',
    );
  }

  void _buildExtendedJointsScene() {
    registerJointComponents(_world);
    registerForceFieldComponent(_world);
    _world.addSystem(JointSystem());
    _world.addSystem(ForceFieldSystem());
    _world.addSystem(MovementSystem());

    final field = _world.spawn();
    _world.componentsOf<Position>().set(field, Position(400, 250));
    _world.componentsOf<ForceFieldComponent>().set(
      field,
      ForceFieldComponent(radius: 240, strength: _vortexStrength, isRadial: true),
    );
    _spawnShape(400, 250, Shape(kind: ShapeKind.ring, width: 120, height: 120, strokeWidth: 2, colorArgb: 0x554CAF50));
    _spawnLabel(400, 250, 'FIELD', 9, 0x994CAF50, center: true, screenSpace: false);

    final kinds = [JointKind.hinge, JointKind.prismatic, JointKind.weld, JointKind.wheel, JointKind.gear, JointKind.pulley];
    for (var i = 0; i < kinds.length; i++) {
      final x = 120.0 + i * 112.0;
      const ay = 175.0;
      final by = 245.0;
      // Fixed anchor square
      _spawnRect(x, ay, 14, 14, 0xFF90A4AE);
      // Connecting guide rod / track
      final rod = _spawnShape(
        0,
        0,
        Shape(
          kind: ShapeKind.ribbon,
          strokeWidth: 2,
          colorArgb: 0xAA90A4AE,
          points: kinds[i] == JointKind.prismatic ? [x - 30, by, x + 30, by] : [x, ay, x, by],
        ),
      );
      final e = _world.spawn();
      _world.componentsOf<Position>().set(e, Position(x, by));
      _world.componentsOf<Velocity>().set(e, Velocity((i.isEven ? 1 : -1) * 20, 0));
      _world.componentsOf<Joint>().set(
        e,
        Joint(
          kind: kinds[i],
          anchorX: x,
          anchorY: ay,
          length: 70,
          minTranslation: -30,
          maxTranslation: 30,
          motorSpeed: 1.5,
          maxMotorForce: 40,
        ),
      );
      _world.componentsOf<Shape>().set(e, Shape(kind: ShapeKind.circle, width: 22, height: 22, colorArgb: 0xFFFFB74D));
      if (kinds[i] != JointKind.prismatic) {
        _jointRods.add((e, rod, x, ay));
      }
      _spawnLabel(x, 355, kinds[i].name.toUpperCase(), 10, 0xFFE0E0E0, center: true, screenSpace: false);
    }
    _header('EXTENDED JOINTS & FORCE FIELDS (P2)', 'hinge · prismatic · weld · wheel · gear · pulley · force=${_vortexStrength.round()}');
  }

  void _buildCurvesParticlesScene() {
    _world.addSystem(ParticleSystem());
    _world.addSystem(MovementSystem());
    const cx = 400.0;
    const cy = 245.0;
    const pts = [-220.0, 40.0, -90.0, -140.0, 90.0, 160.0, 220.0, -20.0];
    // Control handles
    _spawnShape(
      cx,
      cy,
      Shape(
        kind: ShapeKind.ribbon,
        strokeWidth: 1.5,
        dashLength: 5,
        gapLength: 4,
        colorArgb: 0x88FFAB40,
        points: [pts[0], pts[1], pts[2], pts[3]],
      ),
    );
    _spawnShape(
      cx,
      cy,
      Shape(
        kind: ShapeKind.ribbon,
        strokeWidth: 1.5,
        dashLength: 5,
        gapLength: 4,
        colorArgb: 0x88FFAB40,
        points: [pts[6], pts[7], pts[4], pts[5]],
      ),
    );
    _spawnShape(
      cx,
      cy,
      Shape(
        kind: ShapeKind.cubicBezier,
        strokeWidth: _shapeStroke,
        colorArgb: 0xFF00E5FF,
        points: pts,
      ),
    );
    // Control point markers
    for (var i = 0; i < pts.length; i += 2) {
      final isHandle = i == 2 || i == 4;
      _spawnShape(
        cx + pts[i],
        cy + pts[i + 1],
        Shape(
          kind: ShapeKind.circle,
          width: isHandle ? 10 : 12,
          height: isHandle ? 10 : 12,
          colorArgb: isHandle ? 0xFFFFAB40 : 0xFFFFFFFF,
        ),
      );
    }
    _spawnShape(
      210,
      275,
      Shape(
        kind: ShapeKind.texturedPolygon,
        colorArgb: 0xFFFFD54F,
        points: const [-32, -22, 0, -44, 38, -14, 24, 32, -22, 24],
      ),
    );
    final em = _world.spawn();
    _world.componentsOf<Position>().set(em, Position(540, 260));
    _world.componentsOf<ParticleEmitter>().set(
      em,
      ParticleEmitter(
        rate: _particleRate,
        speedMin: 35,
        speedMax: 110,
        lifetimeMin: 0.65,
        lifetimeMax: 1.3,
        startScale: 1.2,
        endScale: 0.3,
        colorRamp: const [0xFFFFEE58, 0xFFFF5722, 0xFFE91E63],
        trailEnabled: true,
        trailLength: 6,
      ),
    );
    _spawnLabel(210, 340, 'texturedPolygon', 10, 0xFFFFD54F, center: true, screenSpace: false);
    _spawnLabel(400, 128, 'cubicBezier + handles', 10, 0xFF00E5FF, center: true, screenSpace: false);
    _spawnLabel(540, 340, 'colorRamp + trails', 10, 0xFFFF8A65, center: true, screenSpace: false);
    _header('BEZIER CURVES & PARTICLE TRAILS (P2)', 'stroke=${_shapeStroke.round()}px · rate=${_particleRate.round()}/s · live colorRamp + ring-buffer trails');
  }

  void _buildKeyframeStemBinaryScene() {
    final track = FloatKeyframeTrack(
      const [
        FloatKeyframe(0.0, 0.0, curve: EaseCurve.easeInOutCubic),
        FloatKeyframe(1.0, 100.0),
      ],
      loop: true,
    );
    final clock = BeatClock(bpm: 120)..advance(2.0);
    final mixer = StemMixer(
      clock: clock,
      stems: [
        MusicStem(name: 'drums', volume: 0.85, targetVolume: 1.0),
        MusicStem(name: 'bass', volume: 0.55, targetVolume: 0.55),
      ],
    )..update(0.1);
    final bw = BinaryWriter()
      ..writeInt32(42)
      ..writeFloat64(track.sample(0.35))
      ..writeString('zarvan-p3');
    final bytes = bw.toBytesView();
    final br = BinaryReader(bytes);
    final id = br.readInt32();
    final val = br.readFloat64();
    final tag = br.readString();

    // Keyframe EaseCurve graph
    _spawnRect(250, 240, 240, 140, 0xFF1F2A3A);
    final curvePts = <double>[];
    for (var i = 0; i <= 16; i++) {
      final t = i / 16.0;
      curvePts
        ..add(145 + t * 210)
        ..add(290 - (track.sample(t) / 100.0) * 100);
    }
    _spawnShape(0, 0, Shape(kind: ShapeKind.ribbon, strokeWidth: 3, colorArgb: 0xFF00E5FF, zIndex: 2, points: curvePts));
    final markerT = 0.35;
    _kfDotEntity = _spawnShape(145 + markerT * 210, 290 - (val / 100.0) * 100, Shape(kind: ShapeKind.circle, width: 12, height: 12, colorArgb: 0xFFFFD54F, zIndex: 3));
    _kfLabelEntity = _world.spawn();
    _world.setComponent(_kfLabelEntity!, Position(250, 326));
    _world.setComponent(_kfLabelEntity!, ztext.Text('EaseInOutCubic(0.35) = ${val.toStringAsFixed(1)}', fontSize: 10, colorArgb: 0xFFFFD54F, screenSpace: false, align: ztext.TextAlignment.center, zIndex: 100));

    // StemMixer bars (explicit zIndex: 2 so bars render above background panel)
    _spawnRect(560, 210, 250, 90, 0xFF1F2A3A);
    _stemDrumBar = _spawnShape(510, 232 - mixer['drums']!.volume * 24, Shape(kind: ShapeKind.roundedRect, width: 34, height: mixer['drums']!.volume * 48, colorArgb: 0xFF81C784, zIndex: 2));
    _stemBassBar = _spawnShape(610, 232 - mixer['bass']!.volume * 24, Shape(kind: ShapeKind.roundedRect, width: 34, height: mixer['bass']!.volume * 48, colorArgb: 0xFF64B5F6, zIndex: 2));
    _spawnLabel(510, 246, 'DRUMS', 9, 0xFF81C784, center: true, screenSpace: false);
    _spawnLabel(610, 246, 'BASS', 9, 0xFF64B5F6, center: true, screenSpace: false);
    _spawnLabel(560, 178, 'StemMixer @ beat ${clock.beatIndex}', 10, 0xFFE0E0E0, center: true, screenSpace: false);

    // BinaryCodec card (pure ASCII arrow, no tofu!)
    _spawnRect(560, 305, 250, 62, 0xFF1F2A3A);
    _spawnLabel(560, 294, 'BinaryCodec: ${bytes.length} bytes', 11, 0xFF64B5F6, center: true, screenSpace: false);
    _spawnLabel(560, 316, '-> id=$id  tag="$tag"', 11, 0xFFFFFFFF, center: true, screenSpace: false);

    _header('KEYFRAMES, STEMMIXER & BINARY (P3)', 'Live curve graph · stem bars · ${bytes.length}-byte binary round-trip');
  }

  void _buildStudioToolsScene() {
    const pkgs = [
      ('zarvan_studio', 'Level / Graph / Clip editors · Dart LSP & DAP debugger · Live preview'),
      ('zarvan_tools', 'CLI + MCP/HTTP/JSON-RPC servers · Build pipelines · Release ops'),
      ('zarvan_ads', 'AdMob / Tapsell clients, consent/UMP & interstitial pacing'),
      ('zarvan_analytics', 'Durable analytics client & game activity helpers'),
    ];
    final p = pkgs[_studioPkgIdx % pkgs.length];
    _spawnRect(400, 245, 660, 155, 0xFF1F2A3A);
    _spawnLabel(400, 212, p.$1, 20, 0xFFFFD54F, center: true, screenSpace: false);
    _spawnLabel(400, 256, p.$2, 12, 0xFFFFFFFF, center: true, screenSpace: false);
    _header('STUDIO & TOOLING', '${_studioPkgIdx + 1}/${pkgs.length} authoring & tooling packages');
  }

  void _rollDeterministicBt() {
    final log = <String>[];
    final e = _world.spawn();
    final ctx = BTContext(WorldView(_world), e, blackboard: {'_bt_rng': DeterministicRandom(_seed)});
    BTRandomSelector(
      id: 'showcase_sel',
      children: [
        _LogBtNode('Patrol', log),
        _LogBtNode('Chase', log),
        _LogBtNode('Guard', log),
        _LogBtNode('Flee', log),
      ],
    ).tick(ctx);
    _world.destroy(e);
    setState(() {
      _lastBtOrder = log.join(' -> ');
      _log('Rolled BT (seed=$_seed): $_lastBtOrder');
    });
  }

  void _header(String title, String subtitle) {
    _spawnLabel(28, 22, title, 18, 0xFFFFFFFF);
    _spawnLabel(28, 46, subtitle, 11, 0xFFC8A66A);
  }

  void _spawnRect(double x, double y, double w, double h, int color) {
    final id = _world.spawn();
    _world.setComponent(id, Position(x, y));
    _world.setComponent(id, Shape(kind: ShapeKind.roundedRect, width: w, height: h, cornerRadius: 4, colorArgb: color));
  }

  void _spawnLabel(
    double x,
    double y,
    String text,
    double size,
    int color, {
    bool center = false,
    bool screenSpace = true,
  }) {
    final id = _world.spawn();
    _world.setComponent(id, Position(x, y));
    _world.setComponent(
      id,
      ztext.Text(
        text,
        fontSize: size,
        colorArgb: color,
        screenSpace: screenSpace,
        align: center ? ztext.TextAlignment.center : ztext.TextAlignment.left,
        zIndex: 100,
      ),
    );
  }

  Widget _wrapPostFx(Widget child) {
    if (_activeScene != ShowcaseSceneId.postFx) return child;
    final out = switch (_postFxPreset) {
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
    return colorblindFiltered(_colorblindMode, out);
  }

  Widget _buildStage() {
    final view = EngineView(
      key: ValueKey('${_activeScene.name}_${_ySort}_${_seed}_${_procMode}_${_shaderEffectIdx}_${_particlePreset}_$_genreIndex'),
      world: _world,
      atlasRegistry: _atlas,
      camera: _camera,
      ySort: _ySort,
      backgroundColor: const Color(0xFF0E131B),
      dayNightCycle: _dayNight,
      ambientBrightness: 1.0,
      frameStats: _frameStats,
      viewportConfig: const ViewportConfig.fittingWorld(_worldW, _worldH),
      onPostTick: _onPostTick,
    );
    return ClipRect(child: _wrapPostFx(view));
  }

  Widget _buildSearchAndFilters({required bool compact}) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(8, 8, 8, compact ? 4 : 6),
          child: TextField(
            style: const TextStyle(fontSize: 12, color: Colors.white),
            decoration: InputDecoration(
              isDense: true,
              hintText: 'Search ${ShowcaseSceneId.values.length} features…',
              hintStyle: const TextStyle(fontSize: 12, color: Colors.white38),
              prefixIcon: const Icon(Icons.search, size: 16),
              suffixIcon: _searchQuery.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close, size: 14),
                      onPressed: () => setState(() => _searchQuery = ''),
                    ),
              filled: true,
              fillColor: const Color(0xFF0E131B),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide.none,
              ),
              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            ),
            onChanged: (v) => setState(() => _searchQuery = v),
          ),
        ),
        SizedBox(
          height: 34,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            children: [
              for (final cat in ShowcaseCategory.values)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: FilterChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(
                      '${cat.label} (${countScenesForCategory(cat, _searchQuery)})',
                      style: const TextStyle(fontSize: 10),
                    ),
                    selected: _activeCategory == cat,
                    onSelected: (_) => setState(() => _activeCategory = cat),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSceneList({required bool vertical}) {
    final scenes = _filteredScenes;
    if (vertical) {
      return Column(
        children: [
          _buildSearchAndFilters(compact: false),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '${scenes.length} / ${ShowcaseSceneId.values.length} scenes',
                style: const TextStyle(fontSize: 10, color: Colors.white54),
              ),
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              itemCount: scenes.length,
              itemBuilder: (_, i) {
                final scene = scenes[i];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: ListTile(
                    dense: true,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    selected: _activeScene == scene,
                    selectedTileColor: const Color(0xFF23324A),
                    leading: Icon(scene.icon, size: 16, color: const Color(0xFFC8A66A)),
                    title: Text(scene.title, style: const TextStyle(fontSize: 12, color: Colors.white)),
                    subtitle: Text(
                      scene.packageName,
                      style: const TextStyle(fontSize: 9, color: Colors.white38),
                    ),
                    onTap: () => _selectScene(scene),
                  ),
                );
              },
            ),
          ),
        ],
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildSearchAndFilters(compact: true),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(
            children: [
              for (final scene in scenes)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    visualDensity: VisualDensity.compact,
                    avatar: Icon(scene.icon, size: 14, color: const Color(0xFFC8A66A)),
                    label: Text(scene.title, style: const TextStyle(fontSize: 11)),
                    selected: _activeScene == scene,
                    onSelected: (_) => _selectScene(scene),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _buildSceneControls() {
    switch (_activeScene) {
      case ShowcaseSceneId.ecs:
        return [
          Text('Speed: ${_ecsSpeed.toStringAsFixed(1)}x', style: const TextStyle(fontSize: 11, color: Colors.white70)),
          Slider(value: _ecsSpeed, min: 0.2, max: 3.0, onChanged: (v) => setState(() { _ecsSpeed = v; _rebuildScene(); })),
          ElevatedButton(
            onPressed: () => setState(() {
              for (var i = 0; i < 5; i++) {
                final id = _world.spawn();
                _world.setComponent(id, Position(400, 240));
                _world.setComponent(id, Velocity((i - 2) * 45.0, -70 + i * 25.0));
                _world.setComponent(id, Collider(14));
                _world.setComponent(id, Shape(kind: ShapeKind.circle, width: 28, height: 28, colorArgb: 0xFFFFD54F));
              }
              _log('Spawned burst of 5 entities');
            }),
            child: const Text('Spawn Burst (+5)', style: TextStyle(fontSize: 11)),
          ),
        ];
      case ShowcaseSceneId.variables:
        return [
          Text('game.score: $_varScore', style: const TextStyle(fontSize: 11, color: Colors.white70)),
          Slider(value: _varScore.toDouble(), min: 0, max: 300, onChanged: (v) => setState(() { _varScore = v.toInt(); _rebuildScene(); })),
          Wrap(
            spacing: 4,
            children: [
              for (final preset in [40, 120, 220, 300])
                ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  label: Text('$preset', style: const TextStyle(fontSize: 10)),
                  selected: _varScore == preset,
                  onSelected: (_) => setState(() { _varScore = preset; _rebuildScene(); _log('Set game.score = $preset'); }),
                ),
            ],
          ),
        ];
      case ShowcaseSceneId.hierarchy:
        return [
          ElevatedButton(
            onPressed: () => setState(() {
              _eventCount++;
              _log('Published EventBus ping #$_eventCount');
              _rebuildScene();
            }),
            child: Text('Emit Event ($_eventCount)', style: const TextStyle(fontSize: 11)),
          ),
        ];
      case ShowcaseSceneId.replay:
      case ShowcaseSceneId.procedural:
        return [
          if (_activeScene == ShowcaseSceneId.procedural)
            Wrap(
              spacing: 6,
              children: [
                for (final (idx, label) in [(0, 'Maze'), (1, 'Noise'), (2, 'BSP'), (3, 'CA'), (4, 'Perlin'), (5, 'Poisson'), (6, 'Walk'), (7, 'Voronoi')])
                  ChoiceChip(
                    label: Text(label, style: const TextStyle(fontSize: 10)),
                    selected: _procMode == idx,
                    onSelected: (_) => setState(() { _procMode = idx; _rebuildScene(); _log('Procedural -> $label'); }),
                  ),
              ],
            ),
          const SizedBox(height: 6),
          ElevatedButton(
            onPressed: () => setState(() { _seed++; _rebuildScene(); _log('Seed -> $_seed'); }),
            child: Text('Next Seed ($_seed)', style: const TextStyle(fontSize: 11)),
          ),
        ];
      case ShowcaseSceneId.collisions:
        return [
          Text('Collisions: $_collisionCount', style: const TextStyle(fontSize: 11, color: Colors.white)),
          Text('Speed: ${_ecsSpeed.toStringAsFixed(1)}x', style: const TextStyle(fontSize: 11, color: Colors.white70)),
          Slider(value: _ecsSpeed, min: 0.2, max: 3.0, onChanged: (v) => setState(() { _ecsSpeed = v; _rebuildScene(); })),
        ];
      case ShowcaseSceneId.raycast:
        return [
          Text('Hits: $_lastRaycastSummary', style: const TextStyle(fontSize: 11, color: Colors.white)),
          Text('Ray angle: ${_rayAngleDeg.toInt()}°', style: const TextStyle(fontSize: 11, color: Colors.white70)),
          Slider(value: _rayAngleDeg, min: -35, max: 35, onChanged: (v) => setState(() => _rayAngleDeg = v)),
        ];
      case ShowcaseSceneId.rigidBodies:
        return [
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('VortexForce', style: TextStyle(fontSize: 11, color: Colors.white)),
            value: _vortexEnabled,
            onChanged: (v) => setState(() { _vortexEnabled = v; _rebuildScene(); }),
          ),
          Text('Vortex strength: ${_vortexStrength.toInt()}', style: const TextStyle(fontSize: 11, color: Colors.white70)),
          Slider(value: _vortexStrength, min: 60, max: 480, onChanged: (v) => setState(() { _vortexStrength = v; _rebuildScene(); })),
          ElevatedButton(
            onPressed: () {
              _rbWorld?.applyRadialExplosion(cx: 400, cy: 260, radius: 260, impulseStrength: 380);
              _log('Triggered radial explosion impulse');
            },
            child: const Text('Radial Explosion', style: TextStyle(fontSize: 11)),
          ),
        ];
      case ShowcaseSceneId.jointsRope:
        return [
          Text('Wind: ${_ropeWind.toInt()}', style: const TextStyle(fontSize: 11, color: Colors.white70)),
          Slider(value: _ropeWind, min: -200, max: 200, onChanged: (v) => setState(() { _ropeWind = v; _rebuildScene(); })),
        ];
      case ShowcaseSceneId.rendering:
        return [
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('EngineView.ySort', style: TextStyle(fontSize: 11, color: Colors.white)),
            value: _ySort,
            onChanged: (v) => setState(() { _ySort = v; _rebuildScene(); _log('ySort -> $v'); }),
          ),
          Text('Stroke width: ${_shapeStroke.toInt()}px', style: const TextStyle(fontSize: 11, color: Colors.white70)),
          Slider(value: _shapeStroke, min: 2, max: 16, onChanged: (v) => setState(() { _shapeStroke = v; _rebuildScene(); })),
        ];
      case ShowcaseSceneId.camera:
        return [
          Text('Rotation: ${_cameraRotationDeg.toInt()}°', style: const TextStyle(fontSize: 11, color: Colors.white70)),
          Slider(value: _cameraRotationDeg, min: -180, max: 180, onChanged: (v) => setState(() { _cameraRotationDeg = v; _camera.rotation = v * math.pi / 180; })),
          Text('Zoom: ${_camera.zoom.toStringAsFixed(2)}x', style: const TextStyle(fontSize: 11, color: Colors.white70)),
          Slider(value: _camera.zoom, min: 0.5, max: 2.0, onChanged: (v) => setState(() => _camera.zoom = v)),
          Text('Shake magnitude: ${_cameraShakeMag.toInt()}', style: const TextStyle(fontSize: 11, color: Colors.white70)),
          Slider(value: _cameraShakeMag, min: 2, max: 40, onChanged: (v) => setState(() => _cameraShakeMag = v)),
          ElevatedButton(
            onPressed: () {
              _camera.shake(magnitude: _cameraShakeMag, duration: 0.35);
              _log('Camera shake mag=${_cameraShakeMag.toInt()}');
            },
            child: const Text('Camera Shake', style: TextStyle(fontSize: 11)),
          ),
        ];
      case ShowcaseSceneId.lighting:
        return [
          Text('Hour: ${_dayHour.toStringAsFixed(1)}h', style: const TextStyle(fontSize: 11, color: Colors.white70)),
          Slider(value: _dayHour, min: 0, max: 24, onChanged: (v) => setState(() => _dayHour = v)),
          Wrap(
            spacing: 4,
            children: [
              for (final w in Weather.values)
                ChoiceChip(
                  label: Text(w.name, style: const TextStyle(fontSize: 10)),
                  selected: _weather == w,
                  onSelected: (_) => setState(() { _weather = w; _log('Weather -> ${w.name}'); }),
                ),
            ],
          ),
        ];
      case ShowcaseSceneId.particles:
        return [
          Wrap(
            spacing: 4,
            children: [
              for (final (idx, label) in [(0, 'Smoke'), (1, 'Explosion'), (2, 'Sparks'), (3, 'Dust')])
                ChoiceChip(
                  label: Text(label, style: const TextStyle(fontSize: 10)),
                  selected: _particlePreset == idx,
                  onSelected: (_) => setState(() { _particlePreset = idx; _rebuildScene(); }),
                ),
            ],
          ),
          Text('Rate: ${_particleRate.toInt()}/s', style: const TextStyle(fontSize: 11, color: Colors.white70)),
          Slider(value: _particleRate, min: 5, max: 90, onChanged: (v) => setState(() { _particleRate = v; _rebuildScene(); })),
          ElevatedButton.icon(
            onPressed: () => setState(() { _rebuildScene(); _log('Triggered particle burst'); }),
            icon: const Icon(Icons.auto_awesome, size: 14),
            label: const Text('Trigger Burst', style: TextStyle(fontSize: 11)),
          ),
        ];
      case ShowcaseSceneId.postFx:
        return [
          Wrap(
            spacing: 4,
            children: [
              for (final (idx, label) in [(0, 'Off'), (1, 'Grade'), (2, 'CRT'), (3, 'Bloom')])
                ChoiceChip(
                  label: Text(label, style: const TextStyle(fontSize: 10)),
                  selected: _postFxPreset == idx,
                  onSelected: (_) => setState(() => _postFxPreset = idx),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 4,
            children: [
              for (final mode in ['none', 'protanopia', 'deuteranopia', 'tritanopia'])
                ChoiceChip(
                  label: Text(mode, style: const TextStyle(fontSize: 9)),
                  selected: _colorblindMode == mode,
                  onSelected: (_) => setState(() => _colorblindMode = mode),
                ),
            ],
          ),
        ];
      case ShowcaseSceneId.shaderEffects:
        return [
          Text('Size: ${_shaderSize.toInt()}px', style: const TextStyle(fontSize: 11, color: Colors.white70)),
          Slider(value: _shaderSize, min: 80, max: 360, onChanged: (v) => setState(() { _shaderSize = v; _rebuildScene(); })),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              for (var i = 0; i < _allShaderEffectKinds.length; i++)
                ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  label: Text(_allShaderEffectKinds[i], style: const TextStyle(fontSize: 9)),
                  selected: _shaderEffectIdx == i,
                  onSelected: (_) => setState(() { _shaderEffectIdx = i; _rebuildScene(); }),
                ),
            ],
          ),
        ];
      case ShowcaseSceneId.inputBuffer:
        return [
          Text('Window: ${_bufferWindow.toStringAsFixed(2)}s', style: const TextStyle(fontSize: 11, color: Colors.white70)),
          Slider(value: _bufferWindow, min: 0.1, max: 1.5, onChanged: (v) => setState(() => _bufferWindow = v)),
          Wrap(
            spacing: 6,
            children: [
              ElevatedButton(
                onPressed: () => setState(() { _inputBuffer.buffer('jump', windowSeconds: _bufferWindow); _log('Buffered "jump" (${_bufferWindow.toStringAsFixed(2)}s)'); }),
                child: const Text('Buffer Jump', style: TextStyle(fontSize: 11)),
              ),
              OutlinedButton(
                onPressed: () => setState(() { _lastConsumed = _inputBuffer.consume('jump') ? 'HIT' : 'EMPTY'; _log('Consume -> $_lastConsumed'); }),
                child: const Text('Consume', style: TextStyle(fontSize: 11)),
              ),
            ],
          ),
        ];
      case ShowcaseSceneId.audioSpatial:
        return [
          Text('Distance: ${_audioDistance.toInt()}', style: const TextStyle(fontSize: 11, color: Colors.white70)),
          Slider(value: _audioDistance, min: 0, max: 400, onChanged: (v) => setState(() { _audioDistance = v; _rebuildScene(); })),
          Text('Doppler velocity: ${_audioDopplerVel.toInt()}', style: const TextStyle(fontSize: 11, color: Colors.white70)),
          Slider(value: _audioDopplerVel, min: -150, max: 150, onChanged: (v) => setState(() { _audioDopplerVel = v; _rebuildScene(); })),
          const SizedBox(height: 6),
          ElevatedButton.icon(
            onPressed: () {
              final params = calculateSpatialAudioParams(
                sourceX: _audioDistance,
                sourceY: 0,
                listenerX: 0,
                listenerY: 0,
                sourceVelocityX: _audioDopplerVel,
                config: const SpatialAudioConfig(maxDistance: 400, enableDoppler: true),
              );
              final status = playShowcaseTestTone(
                volume: params.volume,
                pan: params.balance,
                pitch: params.dopplerShift,
              );
              setState(() => _log(status));
            },
            icon: const Icon(Icons.play_arrow, size: 14),
            label: const Text('Play Test Tone', style: TextStyle(fontSize: 11)),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 4,
            children: [
              for (final (label, pan) in [('Pan L', -0.9), ('Center', 0.0), ('Pan R', 0.9)])
                OutlinedButton(
                  onPressed: () {
                    final status = playShowcaseTestTone(volume: 0.75, pan: pan, pitch: 1.0);
                    setState(() => _log('$label -> $status'));
                  },
                  child: Text(label, style: const TextStyle(fontSize: 10)),
                ),
            ],
          ),
        ];
      case ShowcaseSceneId.aiBtFsm:
        return [
          Wrap(
            spacing: 6,
            children: [
              ElevatedButton(
                onPressed: () { _seed++; _rollDeterministicBt(); },
                child: Text('Roll BT (seed $_seed)', style: const TextStyle(fontSize: 11)),
              ),
              OutlinedButton(
                onPressed: () => setState(() {
                  _fsmStateIdx = (_fsmStateIdx + 1) % 4;
                  _rebuildScene();
                  _log('FSM -> ${const ['IDLE', 'PATROL', 'ALERT', 'CHASE'][_fsmStateIdx]}');
                }),
                child: const Text('Step FSM', style: TextStyle(fontSize: 11)),
              ),
            ],
          ),
        ];
      case ShowcaseSceneId.pathfinding:
        return [
          Wrap(
            spacing: 6,
            children: [
              ElevatedButton(
                onPressed: () => setState(() {
                  final r = math.Random(_seed++).nextInt(40) + 1;
                  if (_blockedCells.contains(r)) {
                    _blockedCells.remove(r);
                  } else {
                    _blockedCells.add(r);
                  }
                  _rebuildScene();
                  _log('Toggled wall cell $r');
                }),
                child: const Text('Toggle Wall', style: TextStyle(fontSize: 11)),
              ),
              OutlinedButton(
                onPressed: () => setState(() { _blockedCells.clear(); _rebuildScene(); _log('Cleared walls'); }),
                child: const Text('Clear', style: TextStyle(fontSize: 11)),
              ),
            ],
          ),
        ];
      case ShowcaseSceneId.dialogueI18n:
        return [
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('Persian (RTL)', style: TextStyle(fontSize: 11, color: Colors.white)),
            value: _rtlPreview,
            onChanged: (v) => setState(() { _rtlPreview = v; _rebuildScene(); }),
          ),
          Wrap(
            spacing: 4,
            children: [
              for (final (node, label) in [('start', 'Welcome'), ('quest', 'Quest'), ('lore', 'Lore')])
                ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  label: Text(label, style: const TextStyle(fontSize: 10)),
                  selected: _dialogueNode == node,
                  onSelected: (_) => setState(() { _dialogueNode = node; _rebuildScene(); _log('Dialogue -> $node'); }),
                ),
            ],
          ),
        ];
      case ShowcaseSceneId.networking:
        return [
          Text('Latency: ${_netLatencyMs}ms', style: const TextStyle(fontSize: 11, color: Colors.white70)),
          Slider(value: _netLatencyMs.toDouble(), min: 0, max: 200, onChanged: (v) => setState(() { _netLatencyMs = v.toInt(); _rebuildScene(); })),
          Text('Packet drop: $_netDropPct%', style: const TextStyle(fontSize: 11, color: Colors.white70)),
          Slider(value: _netDropPct.toDouble(), min: 0, max: 30, onChanged: (v) => setState(() { _netDropPct = v.toInt(); _rebuildScene(); })),
        ];
      case ShowcaseSceneId.parallax:
        return [
          Text('Layers: $_parallaxLayers', style: const TextStyle(fontSize: 11, color: Colors.white70)),
          Slider(value: _parallaxLayers.toDouble(), min: 1, max: 5, divisions: 4, onChanged: (v) => setState(() { _parallaxLayers = v.toInt(); _rebuildScene(); })),
        ];
      case ShowcaseSceneId.tilemap:
        return [
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('Show 4-bit bitmask', style: TextStyle(fontSize: 11, color: Colors.white)),
            value: _showTileBitmask,
            onChanged: (v) => setState(() { _showTileBitmask = v; _rebuildScene(); }),
          ),
        ];
      case ShowcaseSceneId.databaseSave:
        return [
          Text('Records: $_dbRecords', style: const TextStyle(fontSize: 11, color: Colors.white70)),
          Wrap(
            spacing: 6,
            children: [
              ElevatedButton(
                onPressed: () => setState(() { _dbRecords++; _rebuildScene(); _log('Inserted DB record #$_dbRecords'); }),
                child: const Text('Insert', style: TextStyle(fontSize: 11)),
              ),
              OutlinedButton(
                onPressed: () => setState(() { _dbRecords = 0; _rebuildScene(); _log('Cleared DB records'); }),
                child: const Text('Clear', style: TextStyle(fontSize: 11)),
              ),
            ],
          ),
        ];
      case ShowcaseSceneId.studioTools:
        return [
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              for (final (idx, label) in [(0, 'Studio'), (1, 'Tools'), (2, 'Ads'), (3, 'Analytics')])
                ChoiceChip(
                  label: Text(label, style: const TextStyle(fontSize: 10)),
                  selected: _studioPkgIdx == idx,
                  onSelected: (_) => setState(() { _studioPkgIdx = idx; _rebuildScene(); }),
                ),
            ],
          ),
        ];
      case ShowcaseSceneId.gameplayGenres:
        return [
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              for (final (idx, label) in const [
                (0, 'Platformer'),
                (1, 'Strategy'),
                (2, 'Idle'),
                (3, 'Quiz'),
                (4, 'Match-3'),
                (5, 'Factory'),
                (6, 'Achievements'),
              ])
                ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  label: Text(label, style: const TextStyle(fontSize: 9.5)),
                  selected: _genreIndex == idx,
                  onSelected: (_) => setState(() { _genreIndex = idx; _rebuildScene(); _log('Genre -> $label'); }),
                ),
            ],
          ),
        ];
      case ShowcaseSceneId.navMeshRvo:
        return [
          const Text('Polygon NavMesh2D (min-heap A*) + RVO agents', style: TextStyle(fontSize: 11, color: Colors.white70)),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('Block Center Obstacle', style: TextStyle(fontSize: 11)),
            value: _blockedCells.contains(99),
            onChanged: (v) => setState(() {
              if (v) {
                _blockedCells.add(99);
              } else {
                _blockedCells.remove(99);
              }
              _rebuildScene();
            }),
          ),
        ];
      case ShowcaseSceneId.extendedJoints:
        return [
          Text('Force Field Strength: ${_vortexStrength.round()}', style: const TextStyle(fontSize: 11, color: Colors.white70)),
          Slider(
            value: _vortexStrength,
            min: 0,
            max: 400,
            onChanged: (v) => setState(() { _vortexStrength = v; _rebuildScene(); }),
          ),
        ];
      case ShowcaseSceneId.curvesParticles:
        return [
          Text('Stroke: ${_shapeStroke.toStringAsFixed(0)}px', style: const TextStyle(fontSize: 11, color: Colors.white70)),
          Slider(
            value: _shapeStroke,
            min: 1,
            max: 14,
            onChanged: (v) => setState(() { _shapeStroke = v; _rebuildScene(); }),
          ),
          Text('Particle Rate: ${_particleRate.toStringAsFixed(0)}/s', style: const TextStyle(fontSize: 11, color: Colors.white70)),
          Slider(
            value: _particleRate,
            min: 4,
            max: 60,
            onChanged: (v) => setState(() { _particleRate = v; _rebuildScene(); }),
          ),
        ];
      case ShowcaseSceneId.keyframeStemBinary:
        return [
          const Text('FloatKeyframeTrack + StemMixer + BinaryCodec', style: TextStyle(fontSize: 11, color: Colors.white70)),
          ElevatedButton(
            onPressed: () => setState(() { _rebuildScene(); _log('Sampled keyframe, beat stem & binary round-trip'); }),
            child: const Text('Resample & Encode', style: TextStyle(fontSize: 11)),
          ),
        ];
    }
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
          final debugger = ShowcaseDebuggerPanel(
            tier: tier,
            viewport: size,
            activeScene: _activeScene,
            world: _world,
            camera: _camera,
            paused: _paused,
            tickCount: _tickCount,
            lastPaintMs: _lastPaintMs,
            perf: _perf,
            activeTab: _debuggerTab,
            entityFilter: _entityFilter,
            eventLog: _eventLog,
            controls: _buildSceneControls(),
            onTabChanged: (t) => setState(() => _debuggerTab = t),
            onEntityFilterChanged: (v) => setState(() => _entityFilter = v),
            onTogglePause: () => setState(() {
              _paused = !_paused;
              _log(_paused ? 'Simulation paused' : 'Simulation resumed');
            }),
            onReset: () => setState(() {
              _perf.clear();
              _rebuildScene();
              _log('Scene reset');
            }),
            onClearLog: () => setState(_eventLog.clear),
            onLog: (m) => setState(() => _log(m)),
          );

          final logDock = ShowcaseEventLogDock(
            entries: _eventLog,
            filter: _logFilter,
            paused: _logPaused,
            onFilterChanged: (v) => setState(() => _logFilter = v),
            onTogglePause: () => setState(() => _logPaused = !_logPaused),
            onClear: () => setState(_eventLog.clear),
            onCopyAll: () {
              Clipboard.setData(ClipboardData(text: _eventLog.join('\n')));
              setState(() => _log('Copied ${_eventLog.length} log entries'));
            },
            onEmitTestEvent: () => setState(() {
              _eventCount++;
              _log('EventBus ping #$_eventCount on "${_activeScene.title}"');
            }),
          );

          final centerStage = Column(
            children: [
              Expanded(child: _buildStage()),
              if (tier != ShowcaseTier.mobile) ...[
                const Divider(height: 1, color: Color(0xFF263248)),
                logDock,
              ],
            ],
          );

          return Scaffold(
            backgroundColor: const Color(0xFF0B0F16),
            appBar: AppBar(
              backgroundColor: const Color(0xFF141A24),
              toolbarHeight: tier == ShowcaseTier.mobile ? 44 : 50,
              title: Text(
                'ZARVAN · ${_activeScene.title}',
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
                  SizedBox(width: 245, child: _buildSceneList(vertical: true)),
                  const VerticalDivider(width: 1, color: Color(0xFF263248)),
                  Expanded(child: centerStage),
                  const VerticalDivider(width: 1, color: Color(0xFF263248)),
                  SizedBox(width: 295, child: debugger),
                ],
              ),
              ShowcaseTier.tablet => Column(
                children: [
                  _buildSceneList(vertical: false),
                  Expanded(
                    child: Row(
                      children: [
                        Expanded(child: centerStage),
                        if (_showDebugger) ...[
                          const VerticalDivider(width: 1, color: Color(0xFF263248)),
                          SizedBox(width: 260, child: debugger),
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
                    Expanded(flex: 2, child: debugger),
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
