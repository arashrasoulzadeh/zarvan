import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/widgets.dart' show WidgetsFlutterBinding;
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart' as zf;
import 'arrow_puzzle.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final config = await zf.GameConfig.loadFromAsset('assets/game_config.json');
  zf.runGame(ArrowEscapeGame(config));
}

class ArrowEscapeGame extends zf.Game {
  ArrowEscapeGame(this._config);
  final zf.GameConfig _config;
  final ArrowEscapeScene scene = ArrowEscapeScene();
  @override
  zf.GameConfig get config => _config;
  @override
  zf.Scene createInitialScene() => scene;
}

class ArrowEscapeScene extends zf.Scene {
  final ArrowPuzzle puzzle = ArrowPuzzle();
  final Map<String, EntityId> _arrowEntities = {};
  final Map<String, EntityId> _badgeEntities = {};
  late EntityId _levelText, _modeText, _budgetText, _phaseText, _feedbackText;

  @override
  Future<void> populate(
    World world,
    zf.SceneController scenes,
    GameState state,
  ) async {
    SystemPresets.core(world);
    _spawnWorldArt(world);
    _spawnHud(world);
    _rebuildArrows(world);
    _syncHud(world);
  }

  void _spawnWorldArt(World world) {
    for (var row = 0; row < ArrowPuzzle.boardRows; row++) {
      for (var col = 0; col < ArrowPuzzle.boardColumns; col++) {
        _spawnSprite(
          world,
          270 + col * 82,
          247 + row * 60,
          'dot',
          tint: 0xFF23314A,
          scaleX: .54,
          scaleY: .54,
          z: 0,
        );
      }
    }
    _spawnSprite(
      world,
      1064,
      650,
      'button',
      tint: 0xFF163448,
      scaleX: .88,
      scaleY: .78,
      z: 2,
    );
    _spawnSprite(
      world,
      1184,
      650,
      'button',
      tint: 0xFF3B2945,
      scaleX: .88,
      scaleY: .78,
      z: 2,
    );
    _spawnSprite(
      world,
      1124,
      588,
      'button',
      tint: 0xFF17413D,
      scaleX: 1.65,
      scaleY: .72,
      z: 2,
    );
  }

  void _spawnHud(World world) {
    _levelText = _spawnText(
      world,
      640,
      44,
      'ARROW ESCAPE',
      size: 31,
      color: 0xFFF4F7FF,
      screen: true,
    );
    _modeText = _spawnText(
      world,
      640,
      86,
      'TUTORIAL',
      size: 17,
      color: 0xFF56D9F4,
      screen: true,
    );
    _budgetText = _spawnText(
      world,
      640,
      120,
      'MOVES 6',
      size: 20,
      color: 0xFFFFFFFF,
      screen: true,
    );
    _feedbackText = _spawnText(
      world,
      640,
      171,
      '',
      size: 16,
      color: 0xFFFF8296,
      screen: true,
    );
    _phaseText = _spawnText(
      world,
      640,
      354,
      '',
      size: 36,
      color: 0xFFFFFFFF,
      screen: true,
    );
    _spawnText(
      world,
      1064,
      650,
      'HINT',
      size: 17,
      color: 0xFFE9F7FF,
      screen: true,
    );
    _spawnText(
      world,
      1184,
      650,
      'RESTART',
      size: 14,
      color: 0xFFFFE9F0,
      screen: true,
    );
    _spawnText(
      world,
      1124,
      588,
      'NEXT LEVEL',
      size: 14,
      color: 0xFFE5FFF8,
      screen: true,
    );
  }

  EntityId _spawnText(
    World world,
    double x,
    double y,
    String value, {
    double size = 14,
    int color = 0xFFFFFFFF,
    bool screen = false,
    int z = 10,
  }) {
    final id = world.spawn();
    world.componentsOf<Position>().set(id, Position(x, y));
    world.componentsOf<zf.Text>().set(
      id,
      zf.Text(
        value,
        fontSize: size,
        colorArgb: color,
        screenSpace: screen,
        zIndex: z,
        shadowArgb: 0xFF000000,
      ),
    );
    return id;
  }

  EntityId _spawnSprite(
    World world,
    double x,
    double y,
    String region, {
    int? tint,
    double scaleX = 1,
    double scaleY = 1,
    double rotation = 0,
    int z = 1,
  }) {
    final id = world.spawn();
    world.componentsOf<Position>().set(id, Position(x, y));
    world.componentsOf<zf.Sprite>().set(
      id,
      zf.Sprite(
        'benchmark',
        region,
        tintArgb: tint,
        scaleX: scaleX,
        scaleY: scaleY,
        rotation: rotation,
        zIndex: z,
      ),
    );
    return id;
  }

  void _rebuildArrows(World world) {
    for (final id in [..._arrowEntities.values, ..._badgeEntities.values]) {
      if (world.entities.isAlive(id)) world.destroy(id);
    }
    _arrowEntities.clear();
    _badgeEntities.clear();
    for (final arrow in puzzle.arrows) {
      _arrowEntities[arrow.definition.id] = _spawnSprite(
        world,
        arrow.x,
        arrow.y,
        'arrow',
        tint: arrow.definition.color,
        scaleX: .8,
        scaleY: .76,
        rotation: _rotation(arrow.definition.direction),
        z: 5,
      );
      if (arrow.definition.requires.isNotEmpty || puzzle.isKey(arrow)) {
        final badge = puzzle.isUnlocked(arrow) ? 'KEY' : 'LOCK';
        final label = arrow.definition.id
            .replaceAll('and_', '')
            .replaceAll('_', ' ')
            .toUpperCase();
        _badgeEntities[arrow.definition.id] = _spawnText(
          world,
          arrow.x,
          arrow.y + 24,
          badge + ' · ' + label,
          size: 10,
          color: puzzle.isUnlocked(arrow) ? 0xFF94EDC4 : 0xFFFFB8C6,
          z: 8,
        );
      }
    }
  }

  @override
  void handleTap(World world, zf.SceneController scenes, ui.Offset point) {
    final oldLevel = puzzle.levelIndex;
    final restartTap = _inside(point, 1130, 626, 108, 48);
    final nextTap = _inside(point, 1010, 566, 228, 44);
    puzzle.tapAt(point.dx, point.dy);
    if (oldLevel != puzzle.levelIndex || restartTap || nextTap)
      _rebuildArrows(world);
    _syncHud(world);
  }

  @override
  void update(double dt, World world) {
    puzzle.update(dt);
    for (final arrow in puzzle.arrows) {
      final id = _arrowEntities[arrow.definition.id];
      if (id == null || !world.entities.isAlive(id)) continue;
      if (arrow.removed) {
        world.destroy(id);
        _arrowEntities.remove(arrow.definition.id);
        final badge = _badgeEntities.remove(arrow.definition.id);
        if (badge != null && world.entities.isAlive(badge))
          world.destroy(badge);
        continue;
      }
      final position = world.getComponent<Position>(id)!;
      position.x = arrow.x;
      position.y = arrow.y;
      world.getComponent<zf.Sprite>(id)!.tintArgb = arrow.blocked
          ? 0xFFFF405F
          : arrow.hinted
          ? 0xFFFFFFFF
          : arrow.definition.color;
    }
    for (final arrow in puzzle.arrows) {
      final badge = _badgeEntities[arrow.definition.id];
      if (badge == null || !world.entities.isAlive(badge)) continue;
      final position = world.getComponent<Position>(badge)!;
      position.x = arrow.x;
      position.y = arrow.y + 25;
      final text = world.getComponent<zf.Text>(badge)!;
      final label = arrow.definition.id
          .replaceAll('and_', '')
          .replaceAll('_', ' ')
          .toUpperCase();
      text.text = (puzzle.isUnlocked(arrow) ? 'KEY' : 'LOCK') + ' · ' + label;
      text.colorArgb = puzzle.isUnlocked(arrow) ? 0xFF94EDC4 : 0xFFFFB8C6;
    }
    _syncHud(world);
  }

  void _syncHud(World world) {
    world.getComponent<zf.Text>(_levelText)!.text =
        'ARROW ESCAPE  ·  ' + puzzle.level.title;
    world.getComponent<zf.Text>(_modeText)!.text =
        puzzle.level.budget == ArrowBudget.moves ? 'MOVES MODE' : 'HEARTS MODE';
    world.getComponent<zf.Text>(_budgetText)!.text =
        (puzzle.level.budget == ArrowBudget.moves ? 'MOVES   ' : 'HEARTS   ') +
        puzzle.remaining.toString();
    world.getComponent<zf.Text>(_feedbackText)!.text = puzzle.feedback ?? '';
    final phaseText = switch (puzzle.phase) {
      ArrowPhase.playing => '',
      ArrowPhase.won => 'COMPLETED',
      ArrowPhase.lost => 'FAILED',
    };
    world.getComponent<zf.Text>(_phaseText)!.text = phaseText;
    world.getComponent<zf.Text>(_phaseText)!.colorArgb =
        puzzle.phase == ArrowPhase.won ? 0xFF72E0A2 : 0xFFFF718D;
  }

  @override
  Future<zf.AtlasRegistry> loadAssets() async {
    const width = 256, height = 80;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final paint = ui.Paint()..isAntiAlias = true;
    paint.color = const ui.Color(0xFFCCD7EA);
    canvas.drawCircle(const ui.Offset(4, 4), 3, paint);
    paint.color = const ui.Color(0xFFFFFFFF);
    final arrow = ui.Path()
      ..moveTo(13, 16)
      ..lineTo(69, 16)
      ..moveTo(55, 5)
      ..lineTo(72, 16)
      ..lineTo(55, 27);
    canvas.drawPath(
      arrow,
      paint
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeCap = ui.StrokeCap.round
        ..strokeJoin = ui.StrokeJoin.round,
    );
    paint
      ..style = ui.PaintingStyle.fill
      ..color = const ui.Color(0xFF244158);
    canvas.drawRRect(
      ui.RRect.fromRectAndRadius(
        const ui.Rect.fromLTWH(96, 0, 120, 48),
        const ui.Radius.circular(12),
      ),
      paint,
    );
    canvas.drawRRect(
      ui.RRect.fromRectAndRadius(
        const ui.Rect.fromLTWH(0, 40, 256, 40),
        const ui.Radius.circular(14),
      ),
      paint..color = const ui.Color(0xFF111C30),
    );
    final image = await recorder.endRecording().toImage(width, height);
    return zf.AtlasRegistry()..register(
      'benchmark',
      zf.SpriteAtlas(image, {
        'dot': const ui.Rect.fromLTWH(0, 0, 8, 8),
        'arrow': const ui.Rect.fromLTWH(8, 0, 80, 32),
        'button': const ui.Rect.fromLTWH(96, 0, 120, 48),
        'board': const ui.Rect.fromLTWH(0, 40, 256, 40),
      }),
    );
  }

  static bool _inside(ui.Offset p, double x, double y, double w, double h) =>
      p.dx >= x && p.dx <= x + w && p.dy >= y && p.dy <= y + h;
  static double _rotation(ArrowDirection direction) => switch (direction) {
    ArrowDirection.right => 0,
    ArrowDirection.down => math.pi / 2,
    ArrowDirection.left => math.pi,
    ArrowDirection.up => -math.pi / 2,
  };
}
