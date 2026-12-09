import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';

import 'package:zarvan_core/zarvan_core.dart';

import '../assets/asset_references.dart';
import '../plugins/studio_plugins.dart';
import 'level_geometry.dart';

/// What a pointer gesture does on the canvas. Each tool turns input into
/// commands; none of them mutates the document directly.
enum EditorTool { select, move, paintTile, eraseTile, fill, placeEntity, stamp }

/// The editing session for one level: the document, its undo history, the
/// active tool, and the current selection. Pure Dart, so every tool's behavior
/// is testable without a widget tree.
///
/// Every change goes through [CommandHistory], which is what makes undo and redo
/// exact and what lets a paint drag undo as one step.
class LevelEditor {
  final LevelDocument document;
  final CommandHistory history;

  EditorTool tool = EditorTool.select;

  /// The brush the [EditorTool.stamp] tool applies on a tap: a tile pattern or a
  /// prefab. Null means the tool does nothing.
  Brush? activeBrush;

  /// Resolves a [PrefabBrush]'s project path to the prefab (the screen reads it from
  /// disk). Null result means the prefab is missing, and the tap places nothing.
  Prefab? Function(String path)? prefabLoader;

  /// Sprite names per declared atlas, for the asset-reference check. Null when the
  /// project declares no atlases (nothing to check against).
  Map<String, Set<String>>? atlasRegions;

  /// Pixel dimensions for regions available in the active project atlases.
  Map<String, Size> spriteRegionSizes = {};

  /// The tile id the paint tool writes. Id 0 is empty and is what erase writes.
  int paintTileId = 1;

  /// Active canvas viewport zoom scale, used to keep handle and marker hit
  /// targets usable at low zoom levels.
  double viewportZoom = 1.0;

  /// Sorted non-zero tile IDs available in the level's tile map (from
  /// `regionByTileId`, `legend`, or `tiles`), always including [paintTileId]
  /// and `1` so the tile picker always has valid options.
  List<int> get availableTileIds {
    final ids = <int>{1, if (paintTileId > 0) paintTileId};
    final map = _tileMapEntity()?.components['tileMap'];
    if (map != null) {
      final regions = map['regionByTileId'];
      if (regions is Map) {
        for (final key in regions.keys) {
          final parsed = int.tryParse('$key');
          if (parsed != null && parsed > 0) ids.add(parsed);
        }
      }
      final legend = map['legend'];
      if (legend is Map) {
        for (final value in legend.values) {
          if (value is int && value > 0) ids.add(value);
        }
      }
      final tiles = map['tiles'];
      if (tiles is List) {
        for (final value in tiles) {
          if (value is int && value > 0) ids.add(value);
        }
      }
    }
    return ids.toList()..sort();
  }

  /// Whether the canvas draws the grid, and whether tap and drag positions snap
  /// to it. The grid is in world units; by default one tile.
  bool gridVisible = true;
  bool snapToGrid = false;
  double gridSize = 16;

  /// Layer visibility. Hiding a layer only changes what is drawn; the data stays
  /// the same and still validates and saves.
  bool showTiles = true;
  bool showEntities = true;

  /// Entity visibility and locks are editor-only scene state; they never alter
  /// the saved level JSON. Hidden entities cannot be picked on the canvas.
  final Set<LevelEntity> _hiddenEntities = {};
  final Set<LevelEntity> _lockedEntities = {};

  bool isEntityVisible(LevelEntity entity) => !_hiddenEntities.contains(entity);

  bool isEntityLocked(LevelEntity entity) => _lockedEntities.contains(entity);

  /// Changes visibility for several entities as one undoable scene operation.
  /// Visibility remains editor-only and does not dirty the saved level JSON.
  void setEntitiesVisible(Iterable<LevelEntity> entities, bool visible) {
    final targets = entities
        .toSet()
        .where(
          (entity) =>
              document.entities.contains(entity) &&
              isEntityVisible(entity) != visible,
        )
        .toList(growable: false);
    if (targets.isEmpty) return;
    history.execute(
      _SetEntitiesSceneStateCommand(
        editor: this,
        entities: targets,
        visible: visible,
      ),
    );
  }

  void setEntityVisible(LevelEntity entity, bool visible) =>
      setEntitiesVisible([entity], visible);

  /// Changes lock state for several entities as one undoable scene operation.
  /// Locks remain editor-only and do not dirty the saved level JSON.
  void setEntitiesLocked(Iterable<LevelEntity> entities, bool locked) {
    final targets = entities
        .toSet()
        .where(
          (entity) =>
              document.entities.contains(entity) &&
              isEntityLocked(entity) != locked,
        )
        .toList(growable: false);
    if (targets.isEmpty) return;
    history.execute(
      _SetEntitiesSceneStateCommand(
        editor: this,
        entities: targets,
        locked: locked,
      ),
    );
  }

  void setEntityLocked(LevelEntity entity, bool locked) =>
      setEntitiesLocked([entity], locked);

  void _applyEntityVisibility(LevelEntity entity, bool visible) {
    if (visible) {
      _hiddenEntities.remove(entity);
    } else {
      _hiddenEntities.add(entity);
      _selection.remove(entity);
      if (identical(_selected, entity)) {
        _selected = _selection.isEmpty ? null : _selection.last;
      }
    }
  }

  void _applyEntityLock(LevelEntity entity, bool locked) {
    if (locked) {
      _lockedEntities.add(entity);
    } else {
      _lockedEntities.remove(entity);
    }
  }

  /// Renames [entity] through the undo history. Empty names clear the optional
  /// runtime lookup name, matching the level JSON format.
  void renameEntity(LevelEntity entity, String? name) {
    if (!document.entities.contains(entity) || entity.name == name) return;
    history.execute(_SetEntityNameCommand(entity, name));
  }

  /// Sets the draw order of every renderable component on [entity] as one
  /// undoable edit. Components without a declared integer `zIndex` are left
  /// unchanged.
  void setEntityZIndex(LevelEntity entity, int zIndex) =>
      setEntitiesZIndex([entity], zIndex);

  /// Sets the draw order of every renderable component on [entities] as one
  /// undoable edit. Entities without a declared integer `zIndex` are left
  /// unchanged.
  void setEntitiesZIndex(Iterable<LevelEntity> entities, int zIndex) {
    final commands = <EditCommand>[];
    for (final entity in entities.toSet()) {
      if (!document.entities.contains(entity) || isEntityLocked(entity)) {
        continue;
      }
      for (final entry in entity.components.entries) {
        final field = StudioPlugins.schemas[entry.key]?.fields
            .where(
              (field) => field.name == 'zIndex' && field.type == FieldType.int,
            )
            .firstOrNull;
        if (field == null) continue;
        final rawZIndex = entry.value['zIndex'];
        final defaultZIndex = field.defaultValue;
        final current = rawZIndex is num
            ? rawZIndex.toInt()
            : defaultZIndex is num
            ? defaultZIndex.toInt()
            : 0;
        if (current != zIndex) {
          commands.add(
            SetLayerCommand(
              entity: entity,
              component: entry.key,
              zIndex: zIndex,
            ),
          );
        }
      }
    }
    history.executeGroup('Set draw layer', commands);
  }

  /// [point] moved to the nearest grid intersection when snapping is on, otherwise
  /// unchanged. Used for placing and for where a move lands.
  Offset snapped(Offset point) {
    if (!snapToGrid || gridSize <= 0) return point;
    return Offset(
      (point.dx / gridSize).round() * gridSize,
      (point.dy / gridSize).round() * gridSize,
    );
  }

  /// The component the palette picked, which the place tool gives each new
  /// entity with its schema's starting values. Null places an empty entity.
  String? pendingComponent;

  /// The primary entity in the selection, or null.
  LevelEntity? _selected;
  final Set<LevelEntity> _selection = {};

  LevelEntity? get selected => _selected;

  set selected(LevelEntity? entity) {
    _selected = entity;
    _selection.clear();
    if (entity != null) _selection.add(entity);
  }

  /// Entities in the current selection; [selected] is the primary entity.
  Set<LevelEntity> get selectedEntities => Set.unmodifiable(_selection);
  int get selectionCount => _selection.length;
  bool isEntitySelected(LevelEntity entity) => _selection.contains(entity);
  bool get hasDeletableSelection =>
      _selection.any((entity) => !isEntityLocked(entity));

  Rect? get marqueeRect {
    final start = _marqueeStart;
    final end = _marqueeEnd;
    return start == null || end == null ? null : Rect.fromPoints(start, end);
  }

  void selectEntity(LevelEntity? entity, {bool additive = false}) {
    if (!additive) {
      selected = entity;
      return;
    }
    if (entity == null) return;
    if (_selection.remove(entity)) {
      if (identical(_selected, entity)) {
        _selected = _selection.isEmpty ? null : _selection.last;
      }
    } else {
      _selection.add(entity);
      _selected = entity;
    }
  }

  /// Selects every visible, unlocked entity on a currently visible layer.
  void selectAllVisible() {
    _selection.clear();
    for (final entity in document.entities) {
      final isTileMap = entity.components.containsKey('tileMap');
      if ((!showTiles && isTileMap) || (!showEntities && !isTileMap)) continue;
      if (!isEntityVisible(entity) || isEntityLocked(entity)) continue;
      _selection.add(entity);
    }
    _selected = _selection.lastOrNull;
  }

  _SelectionSnapshot get _selectionSnapshot =>
      _SelectionSnapshot(entities: List.of(_selection), primary: _selected);

  void _restoreSelection(_SelectionSnapshot snapshot) {
    _selection
      ..clear()
      ..addAll(snapshot.entities.where(document.entities.contains));
    _selected = _selection.contains(snapshot.primary)
        ? snapshot.primary
        : _selection.lastOrNull;
  }

  /// An in-progress move: the entity being dragged and where it is now, shown
  /// as a preview until the drag ends and the move is committed.
  LevelEntity? _dragging;
  Map<LevelEntity, Offset>? _dragPositions;
  Map<LevelEntity, Offset>? _dragOrigins;
  Offset _dragOffset = Offset.zero;
  _SpriteResize? _resizing;
  _SelectionSnapshot? _gestureSelectionBefore;
  Offset? _marqueeStart;
  Offset? _marqueeEnd;
  bool _marqueeAdditive = false;

  /// The last point a drag reported, so release can commit at the right place
  /// even though the gesture's end event carries no position.
  Offset? lastDragPoint;

  /// Tile cells painted during the current drag, so the whole stroke undoes as
  /// one step.
  List<EditCommand>? _stroke;
  FlattenTileMapCommand? _strokeFlatten;

  /// The level as last saved or loaded, encoded, so [isDirty] is a plain
  /// comparison. Undoing back to this state is therefore clean again.
  String _savedText;

  LevelEditor(this.document, {LevelDocument? savedDocument})
    : history = CommandHistory(document),
      _savedText = encodeLevelJson((savedDocument ?? document).toJson());

  /// Whether the level differs from its last saved state.
  bool get isDirty => encodeLevelJson(document.toJson()) != _savedText;

  /// Records the current state as saved. Call after a successful write.
  void markSaved() => _savedText = encodeLevelJson(document.toJson());

  /// Geometry for the document as it is right now. Recomputed on each read, so a
  /// view never shows positions from before the latest command.
  LevelGeometry get geometry => LevelGeometry.of(document);

  /// Where [entity] should be drawn: its preview position while it is being
  /// dragged, otherwise its stored position. Null when it has no readable position.
  Offset? displayPositionOf(LevelEntity entity) {
    final index = document.entities.indexOf(entity);
    return index < 0 ? null : displayPositionAt(index);
  }

  /// Reads one entity's display position without reconstructing the tile map
  /// or searching the entity list. Used by the canvas's indexed paint loop.
  Offset? displayPositionAt(int index) {
    final entity = document.entities[index];
    return _dragPositions?[entity] ??
        LevelGeometry.positionOf(entity.components);
  }

  bool get isDragging =>
      _dragging != null ||
      _resizing != null ||
      _marqueeStart != null ||
      _stroke != null;

  // --- pointer gestures ---------------------------------------------------

  /// A tap at world point [point]. Select picks the entity under it, place adds a
  /// new entity there, and the tile tools act on the cell under it.
  void tap(Offset point, {bool additive = false}) {
    switch (tool) {
      case EditorTool.select:
        selectEntity(_entityAt(point), additive: additive);
      case EditorTool.move:
        final hit = _entityAt(point);
        if (hit != null) selectEntity(hit, additive: additive);
      case EditorTool.placeEntity:
        _placeAt(point);
      case EditorTool.paintTile:
      case EditorTool.eraseTile:
        _paintCell(point, tool == EditorTool.paintTile ? paintTileId : 0);
      case EditorTool.fill:
        _fillAt(point);
      case EditorTool.stamp:
        _stampAt(point);
    }
  }

  /// A drag begins at [point]. The selected sprite's handles resize it; move
  /// and tile-paint tools start their corresponding gestures.
  void dragStart(Offset point, {bool additive = false}) {
    lastDragPoint = point;
    _gestureSelectionBefore = _selectionSnapshot;
    switch (tool) {
      case EditorTool.move:
        _beginEntityDrag(point, allowResize: false);
      case EditorTool.paintTile:
      case EditorTool.eraseTile:
        _stroke = [];
        _paintCell(point, tool == EditorTool.paintTile ? paintTileId : 0);
      case EditorTool.select:
        if (!_beginSelectDrag(point, additive: additive)) {
          _beginEntityDrag(point, allowResize: true);
        }
      case EditorTool.placeEntity:
      case EditorTool.fill:
      case EditorTool.stamp:
        break;
    }
  }

  bool _beginSelectDrag(Offset point, {required bool additive}) {
    if (_beginResize(point)) return true;
    final hit = _entityAt(point);
    if (hit != null && !hit.components.containsKey('tileMap')) return false;
    _marqueeStart = point;
    _marqueeEnd = point;
    _marqueeAdditive = additive;
    return true;
  }

  bool _beginResize(Offset point) {
    final resize = _resizeAt(point);
    if (resize == null) return false;
    _resizing = resize;
    selected = resize.entity;
    return true;
  }

  bool _beginEntityDrag(Offset point, {required bool allowResize}) {
    if (allowResize && _beginResize(point)) return true;
    final entity = _entityAt(point);
    if (entity == null) return false;
    final moving = _selection.contains(entity) && _selection.length > 1
        ? _selection.where(
            (item) => isEntityVisible(item) && !isEntityLocked(item),
          )
        : <LevelEntity>[entity];
    if (_selection.contains(entity)) {
      _selected = entity;
    } else {
      selected = entity;
    }
    final positions = geometry.entityPositions;
    final origins = <LevelEntity, Offset>{};
    for (final item in moving) {
      final index = document.entities.indexOf(item);
      origins[item] = positions[index] ?? Offset.zero;
    }
    final origin = origins[entity] ?? Offset.zero;
    _dragOrigins = origins;
    _dragPositions = Map.of(origins);
    _dragging = entity;
    _dragOffset = point - origin;
    return true;
  }

  /// The drag moved to [point].
  void dragUpdate(Offset point) {
    lastDragPoint = point;
    final resizing = _resizing;
    if (resizing != null) {
      _previewResize(resizing, point);
    } else if (_marqueeStart != null) {
      _marqueeEnd = point;
    } else if (_dragging case final dragging?) {
      final origins = _dragOrigins!;
      final target = snapped(point - _dragOffset);
      final delta = target - origins[dragging]!;
      _dragPositions = {
        for (final entry in origins.entries) entry.key: entry.value + delta,
      };
    } else if (_stroke != null) {
      _paintCell(point, tool == EditorTool.paintTile ? paintTileId : 0);
    }
  }

  /// The drag ended at [point]. Move, resize, and paint gestures each commit as
  /// one undo step.
  void dragEnd(Offset point) {
    final marqueeStart = _marqueeStart;
    if (marqueeStart != null) {
      final rect = Rect.fromPoints(marqueeStart, point);
      final additive = _marqueeAdditive;
      _marqueeStart = null;
      _marqueeEnd = null;
      _marqueeAdditive = false;
      _gestureSelectionBefore = null;
      _selectInRect(rect, additive: additive);
      return;
    }
    final resizing = _resizing;
    if (resizing != null) {
      _previewResize(resizing, point);
      _resizing = null;
      final finalX = _number(resizing.sprite['scaleX'], 1);
      final finalY = _number(resizing.sprite['scaleY'], 1);
      final position = resizing.entity.components['position'];
      final finalPosition = Offset(
        _number(position?['x'], resizing.entityPosition.dx),
        _number(position?['y'], resizing.entityPosition.dy),
      );
      resizing.restore();
      final commands = <EditCommand>[];
      if (finalX != resizing.scaleX) {
        commands.add(
          SetComponentFieldCommand(
            entity: resizing.entity,
            component: 'sprite',
            field: 'scaleX',
            value: finalX,
          ),
        );
      }
      if (finalY != resizing.scaleY) {
        commands.add(
          SetComponentFieldCommand(
            entity: resizing.entity,
            component: 'sprite',
            field: 'scaleY',
            value: finalY,
          ),
        );
      }
      if (finalPosition != resizing.entityPosition) {
        commands.add(
          MoveEntityCommand(
            entity: resizing.entity,
            x: finalPosition.dx,
            y: finalPosition.dy,
          ),
        );
      }
      history.executeGroup(
        'Resize ${resizing.entity.name ?? 'entity'}',
        commands,
      );
      _gestureSelectionBefore = null;
      return;
    }
    final moved = _dragging;
    if (moved != null) {
      final at = snapped(point - _dragOffset);
      final origins = _dragOrigins ?? const <LevelEntity, Offset>{};
      final origin = origins[moved] ?? Offset.zero;
      final delta = at - origin;
      _dragging = null;
      _dragPositions = null;
      _dragOrigins = null;
      _dragOffset = Offset.zero;
      final commands = <EditCommand>[
        for (final entry in origins.entries)
          if (delta != Offset.zero)
            MoveEntityCommand(
              entity: entry.key,
              x: entry.value.dx + delta.dx,
              y: entry.value.dy + delta.dy,
            ),
      ];
      if (commands.isNotEmpty) {
        history.executeGroup(
          commands.length == 1
              ? 'Move entity'
              : 'Move ${commands.length} entities',
          commands,
        );
      }
    }
    final stroke = _stroke;
    final strokeFlatten = _strokeFlatten;
    if (stroke != null) {
      _stroke = null;
      _strokeFlatten = null;
      if (strokeFlatten != null) {
        history.recordApplied(strokeFlatten);
      }
      if (stroke.isNotEmpty) {
        history.recordApplied(CompositeCommand('Paint stroke', stroke));
      }
    }
    _gestureSelectionBefore = null;
  }

  void _selectInRect(Rect rect, {required bool additive}) {
    if (!additive) selected = null;
    if (rect.width <= 0 || rect.height <= 0) return;
    final currentGeometry = geometry;
    final mapEntity = _tileMapEntity();
    for (var index = 0; index < document.entities.length; index++) {
      final entity = document.entities[index];
      final isMap = identical(entity, mapEntity);
      if ((!showEntities && !isMap) || (!showTiles && isMap)) continue;
      if (!isEntityVisible(entity) || isEntityLocked(entity)) continue;
      final bounds = _entityBounds(entity, currentGeometry, isMap: isMap);
      if (bounds != null && rect.overlaps(bounds)) {
        _selection.add(entity);
        _selected = entity;
      }
    }
  }

  Rect? _entityBounds(
    LevelEntity entity,
    LevelGeometry currentGeometry, {
    required bool isMap,
  }) {
    final index = document.entities.indexOf(entity);
    if (index < 0) return null;
    if (isMap) {
      final map = currentGeometry.tileMap;
      if (map == null) return null;
      return Rect.fromLTWH(
        currentGeometry.tileOrigin.dx,
        currentGeometry.tileOrigin.dy,
        map.cols * map.tileWidth,
        map.rows * map.tileHeight,
      );
    }
    final position = currentGeometry.entityPositions[index];
    if (position == null) return null;
    final sprite = entity.components['sprite'];
    final atlasId = sprite?['atlasId'];
    final regionName = sprite?['region'];
    final regionSize = atlasId is String && regionName is String
        ? spriteRegionSizes['$atlasId::$regionName']
        : null;
    if (sprite == null || regionSize == null || regionSize.isEmpty) {
      return Rect.fromCenter(center: position, width: 24, height: 24);
    }
    final scaleX = _number(sprite['scaleX'], 1);
    final scaleY = _number(sprite['scaleY'], 1);
    final center =
        position +
        Offset(
          _number(sprite['offsetX'], 0) * scaleX,
          _number(sprite['offsetY'], 0) * scaleY,
        );
    final halfWidth = regionSize.width * scaleX.abs() / 2;
    final halfHeight = regionSize.height * scaleY.abs() / 2;
    final rotation = _number(sprite['rotation'], 0);
    final rotatedHalfWidth =
        halfWidth * math.cos(rotation).abs() +
        halfHeight * math.sin(rotation).abs();
    final rotatedHalfHeight =
        halfWidth * math.sin(rotation).abs() +
        halfHeight * math.cos(rotation).abs();
    return Rect.fromCenter(
      center: center,
      width: rotatedHalfWidth * 2,
      height: rotatedHalfHeight * 2,
    );
  }

  _SpriteResize? _resizeAt(Offset point) {
    final entity = selected;
    if (entity == null ||
        _selection.length != 1 ||
        !document.entities.contains(entity) ||
        !isEntityVisible(entity) ||
        isEntityLocked(entity)) {
      return null;
    }
    final sprite = entity.components['sprite'];
    final atlasId = sprite?['atlasId'];
    final regionName = sprite?['region'];
    if (sprite == null || atlasId is! String || regionName is! String) {
      return null;
    }
    final size = spriteRegionSizes['$atlasId::$regionName'];
    final entityPosition = displayPositionOf(entity);
    if (size == null || entityPosition == null || size.isEmpty) return null;
    final scaleX = _number(sprite['scaleX'], 1);
    final scaleY = _number(sprite['scaleY'], 1);
    final rotation = _number(sprite['rotation'], 0);
    final center =
        entityPosition +
        Offset(
          _number(sprite['offsetX'], 0) * scaleX,
          _number(sprite['offsetY'], 0) * scaleY,
        );
    final halfWidth = size.width * scaleX.abs() / 2;
    final halfHeight = size.height * scaleY.abs() / 2;
    final localPoint = _rotate(point - center, -rotation);
    final handles = <(Offset, int, int)>[
      (Offset(-halfWidth, -halfHeight), -1, -1),
      (Offset(0, -halfHeight), 0, -1),
      (Offset(halfWidth, -halfHeight), 1, -1),
      (Offset(-halfWidth, 0), -1, 0),
      (Offset(halfWidth, 0), 1, 0),
      (Offset(-halfWidth, halfHeight), -1, 1),
      (Offset(0, halfHeight), 0, 1),
      (Offset(halfWidth, halfHeight), 1, 1),
    ];
    final handleRadius = (9.0 / viewportZoom).clamp(4.0, 36.0);
    for (final (handle, horizontal, vertical) in handles) {
      if ((handle - localPoint).distance <= handleRadius) {
        return _SpriteResize(
          entity: entity,
          sprite: sprite,
          entityPosition: entityPosition,
          startPoint: localPoint,
          center: center,
          regionSize: size,
          scaleX: scaleX,
          scaleY: scaleY,
          rotation: rotation,
          horizontal: horizontal,
          vertical: vertical,
        );
      }
    }
    return null;
  }

  bool isResizeHandleAt(Offset point) => _resizeAt(point) != null;

  bool hasEntityAt(Offset point) => _entityAt(point) != null;

  void _previewResize(_SpriteResize resize, Offset point) {
    final delta =
        _rotate(point - resize.center, -resize.rotation) - resize.startPoint;
    final widthMagnitude = resize.horizontal == 0
        ? resize.scaleX.abs()
        : (resize.scaleX.abs() +
                  resize.horizontal * delta.dx / resize.regionSize.width)
              .clamp(0.05, 100.0)
              .toDouble();
    final heightMagnitude = resize.vertical == 0
        ? resize.scaleY.abs()
        : (resize.scaleY.abs() +
                  resize.vertical * delta.dy / resize.regionSize.height)
              .clamp(0.05, 100.0)
              .toDouble();
    final width = resize.scaleX.isNegative ? -widthMagnitude : widthMagnitude;
    final height = resize.scaleY.isNegative
        ? -heightMagnitude
        : heightMagnitude;
    resize.sprite['scaleX'] = width;
    resize.sprite['scaleY'] = height;
    final actualDeltaX = resize.horizontal == 0
        ? 0.0
        : (widthMagnitude - resize.scaleX.abs()) *
              resize.regionSize.width *
              resize.horizontal;
    final actualDeltaY = resize.vertical == 0
        ? 0.0
        : (heightMagnitude - resize.scaleY.abs()) *
              resize.regionSize.height *
              resize.vertical;
    final center =
        resize.center +
        _rotate(Offset(actualDeltaX / 2, actualDeltaY / 2), resize.rotation);
    resize.entity.components['position'] = {
      'x': center.dx - _number(resize.sprite['offsetX'], 0) * width,
      'y': center.dy - _number(resize.sprite['offsetY'], 0) * height,
    };
  }

  static double _number(Object? value, double fallback) =>
      value is num ? value.toDouble() : fallback;

  static Offset _rotate(Offset point, double radians) => Offset(
    point.dx * math.cos(radians) - point.dy * math.sin(radians),
    point.dx * math.sin(radians) + point.dy * math.cos(radians),
  );

  // --- tools --------------------------------------------------------------

  LevelEntity? _entityAt(Offset point) {
    if (!showEntities && !showTiles) return null;
    final currentGeometry = geometry;
    final positions = currentGeometry.entityPositions;
    final map = showTiles ? currentGeometry.tileMap : null;
    final mapEntity = map == null ? null : _tileMapEntity();
    var bestIndex = -1;
    var bestLayer = -0x7fffffff;
    for (var index = 0; index < document.entities.length; index++) {
      final entity = document.entities[index];
      if (_hiddenEntities.contains(entity) ||
          _lockedEntities.contains(entity)) {
        continue;
      }
      final isTileMap = identical(entity, mapEntity) && map != null;
      if (!showEntities && !isTileMap) continue;
      final position =
          positions[index] ?? (isTileMap ? currentGeometry.tileOrigin : null);
      if (position == null) continue;
      final sprite = entity.components['sprite'];
      final atlasId = sprite?['atlasId'];
      final regionName = sprite?['region'];
      final size = atlasId is String && regionName is String
          ? spriteRegionSizes['$atlasId::$regionName']
          : null;
      var hit = false;
      // Unspecified render layers default to zero, matching the renderer.
      var layer = 0;
      if (sprite != null && size != null && !size.isEmpty) {
        final scaleX = _number(sprite['scaleX'], 1);
        final scaleY = _number(sprite['scaleY'], 1);
        final center =
            position +
            Offset(
              _number(sprite['offsetX'], 0) * scaleX,
              _number(sprite['offsetY'], 0) * scaleY,
            );
        final local = _rotate(point - center, -_number(sprite['rotation'], 0));
        hit =
            local.dx.abs() <= size.width * scaleX.abs() / 2 &&
            local.dy.abs() <= size.height * scaleY.abs() / 2;
        layer = _number(sprite['zIndex'], 0).toInt();
      } else if (identical(entity, mapEntity) && map != null) {
        final bounds = Rect.fromLTWH(
          currentGeometry.tileOrigin.dx,
          currentGeometry.tileOrigin.dy,
          map.cols * map.tileWidth,
          map.rows * map.tileHeight,
        );
        hit = bounds.contains(point);
        layer = map.zIndex;
      } else {
        final markerRadius = (12.0 / viewportZoom).clamp(6.0, 48.0);
        hit = (position - point).distance <= markerRadius;
        layer = entity.components.values.fold<int>(0, (highest, fields) {
          final value = fields['zIndex'];
          if (value is! num) return highest;
          final zIndex = value.toInt();
          return zIndex > highest ? zIndex : highest;
        });
      }
      if (hit &&
          (layer > bestLayer || (layer == bestLayer && index > bestIndex))) {
        bestIndex = index;
        bestLayer = layer;
      }
    }
    return bestIndex < 0 ? null : document.entities[bestIndex];
  }

  void _placeAt(Offset at) {
    final point = snapped(at);
    final components = <String, Map<String, dynamic>>{
      'position': {'x': point.dx, 'y': point.dy},
    };
    final pending = pendingComponent;
    if (pending != null && pending != 'position') {
      final schema = StudioPlugins.schemas[pending];
      if (schema != null) components[pending] = Map.of(schema.template);
    }
    final entity = LevelEntity(components: components);
    final before = _selectionSnapshot;
    history.execute(
      _SelectionTransitionCommand(
        editor: this,
        command: AddEntityCommand(entity),
        before: before,
        after: _SelectionSnapshot(entities: [entity], primary: entity),
      ),
    );
  }

  /// Converts the level's tile map to flat ids the first time a tile tool is used,
  /// so tile edits can address cells. Undoable like any other edit.
  /// Applies [activeBrush] at [point] as one undoable step: a tile pattern stamps its
  /// cells from the tapped one (top-left), a prefab brush places the prefab with its
  /// origin at the (snapped) point.
  void _stampAt(Offset point) {
    final brush = activeBrush;
    switch (brush) {
      case null:
        return;
      case TileBrush():
        if (!showTiles) return;
        final cell = _cellAt(point);
        if (cell == null || !_ensureFlatTileMap()) return;
        final command = brush.stampAt(_tileMapEntity()!, cell.$1, cell.$2);
        if (command != null) history.execute(command);
      case PrefabBrush():
        final prefab = prefabLoader?.call(brush.prefabPath);
        if (prefab == null) return;
        final at = snapped(point);
        final command = InstantiatePrefabCommand(prefab, x: at.dx, y: at.dy);
        final before = _selectionSnapshot;
        history.execute(
          _SelectionTransitionCommand(
            editor: this,
            command: command,
            before: before,
            after: const _SelectionSnapshot(entities: [], primary: null),
            afterApplied: () {
              final placed = command.placed;
              if (placed.isEmpty) return before;
              return _SelectionSnapshot(
                entities: placed,
                primary: placed.firstOrNull,
              );
            },
          ),
        );
    }
  }

  /// The selected entities captured as one prefab named [name], or null with
  /// nothing selected. Their positions are stored relative to their shared origin.
  Prefab? prefabFromSelection(String name) {
    final entities = document.entities
        .where(_selection.contains)
        .toList(growable: false);
    return entities.isEmpty ? null : Prefab.fromEntities(name, entities);
  }

  bool _ensureFlatTileMap() {
    final entity = _tileMapEntity();
    if (entity == null) return false;
    if (entity.components['tileMap']!.containsKey('legend')) {
      final command = FlattenTileMapCommand(entity);
      if (_stroke != null) {
        command.apply(document);
        _strokeFlatten = command;
      } else {
        history.execute(command);
      }
    }
    return true;
  }

  LevelEntity? _tileMapEntity() {
    for (final entity in document.entities) {
      if (entity.components.containsKey('tileMap')) return entity;
    }
    return null;
  }

  /// The tile cell at world [point], as (col, row), or null when there is no tile
  /// map or the point is outside it.
  (int, int)? _cellAt(Offset point) {
    final map = geometry.tileMap;
    if (map == null) return null;
    final local = point - geometry.tileOrigin;
    final col = (local.dx / map.tileWidth).floor();
    final row = (local.dy / map.tileHeight).floor();
    if (col < 0 || col >= map.cols || row < 0 || row >= map.rows) return null;
    return (col, row);
  }

  void _paintCell(Offset point, int tileId) {
    if (!showTiles) return;
    final cell = _cellAt(point);
    if (cell == null || !_ensureFlatTileMap()) return;
    final command = SetTileCommand(
      entity: _tileMapEntity()!,
      col: cell.$1,
      row: cell.$2,
      tileId: tileId,
    );
    final stroke = _stroke;
    if (stroke != null) {
      command.apply(document);
      stroke.add(command);
    } else {
      history.execute(command);
    }
  }

  void _fillAt(Offset point) {
    if (!showTiles) return;
    final cell = _cellAt(point);
    if (cell == null || !_ensureFlatTileMap()) return;
    history.execute(
      FillRegionCommand(
        entity: _tileMapEntity()!,
        col: cell.$1,
        row: cell.$2,
        tileId: paintTileId,
      ),
    );
  }

  // --- validation ---------------------------------------------------------

  /// Every problem in the level as it is right now, from the same validator the
  /// CLI runs, so the panel and `zarvan studio validate` agree.
  List<LevelIssue> get issues => [
    ...LevelValidator.forSchemas(StudioPlugins.schemas).validate(document),
    ...checkAssetReferences(document, atlasRegions),
  ];

  /// Selects the entity at [index] in the document, for problems that name one.
  void selectIndex(int index, {bool additive = false}) {
    if (index < 0 || index >= document.entities.length) return;
    selectEntity(document.entities[index], additive: additive);
  }

  // --- history ------------------------------------------------------------

  /// Undoes the latest command. Commands that own a selection transition
  /// restore their prior selection unless the user manually moved selection
  /// onto entities that remain in the document.
  void undo() {
    final selectionBeforeUndo = _selectionSnapshot;
    history.undo();
    _dropMissingSelection();
    if (selectionBeforeUndo.entities.isNotEmpty &&
        selectionBeforeUndo.entities.every(document.entities.contains)) {
      _restoreSelection(selectionBeforeUndo);
    }
  }

  /// Re-applies the latest undone command, keeping selection transitions
  /// synchronized and pruning any missing selection entries.
  void redo() {
    history.redo();
    _dropMissingSelection();
  }

  void _dropMissingSelection() {
    _selection.removeWhere((entity) => !document.entities.contains(entity));
    if (_selected != null && !_selection.contains(_selected)) {
      _selected = _selection.isEmpty ? null : _selection.last;
    }
  }

  // --- deletion -----------------------------------------------------------

  /// Removes selected, unlocked entities as one undoable command.
  void deleteSelected() {
    if (_selection.isEmpty) return;
    final entities = [
      for (final entity in document.entities)
        if (_selection.contains(entity) && !isEntityLocked(entity)) entity,
    ];
    if (entities.isEmpty) return;
    final before = _selectionSnapshot;
    history.execute(
      _SelectionTransitionCommand(
        editor: this,
        command: CompositeCommand(
          entities.length == 1
              ? 'Delete entity'
              : 'Delete ${entities.length} entities',
          [for (final entity in entities) RemoveEntityCommand(entity)],
        ),
        before: before,
        after: const _SelectionSnapshot(entities: [], primary: null),
      ),
    );
  }

  /// Moves the selected, unlocked entities by [direction] times the grid step.
  /// Shift-arrow passes a multiplier of ten for a faster keyboard adjustment.
  void nudgeSelected(Offset direction, {double multiplier = 1}) {
    if (direction == Offset.zero || multiplier <= 0) return;
    final step = (gridSize > 0 ? gridSize : 1.0) * multiplier;
    final delta = direction * step;
    final positions = geometry.entityPositions;
    final commands = <EditCommand>[];
    for (final entity in document.entities) {
      if (!_selection.contains(entity) || isEntityLocked(entity)) continue;
      final index = document.entities.indexOf(entity);
      final position = positions[index];
      if (position == null) continue;
      commands.add(
        MoveEntityCommand(
          entity: entity,
          x: position.dx + delta.dx,
          y: position.dy + delta.dy,
        ),
      );
    }
    history.executeGroup(
      commands.length == 1
          ? 'Nudge entity'
          : 'Nudge ${commands.length} entities',
      commands,
    );
  }

  /// Escape cancels an active canvas gesture; with no gesture, it clears the
  /// current selection. Applied tile cells are reverted in reverse order.
  void cancelGestureOrClearSelection() {
    if (!isDragging) {
      _gestureSelectionBefore = null;
      selected = null;
      return;
    }
    _resizing?.restore();
    _resizing = null;
    final stroke = _stroke;
    if (stroke != null) {
      for (final command in stroke.reversed) {
        command.revert(document);
      }
    }
    _strokeFlatten?.revert(document);
    _strokeFlatten = null;
    _stroke = null;
    _dragging = null;
    _dragPositions = null;
    _dragOrigins = null;
    _dragOffset = Offset.zero;
    _marqueeStart = null;
    _marqueeEnd = null;
    _marqueeAdditive = false;
    final before = _gestureSelectionBefore;
    _gestureSelectionBefore = null;
    if (before != null) _restoreSelection(before);
    lastDragPoint = null;
  }

  /// Duplicates every selected, unlocked entity as one undoable edit and moves
  /// the copies by one grid step (or 16 world units when snapping is disabled).
  /// The copies become the new selection, keeping the original group intact.
  void duplicateSelected() {
    final originals = [
      for (final entity in document.entities)
        if (_selection.contains(entity) && !isEntityLocked(entity)) entity,
    ];
    if (originals.isEmpty) return;

    final step = snapToGrid && gridSize > 0 ? gridSize : 16.0;
    final copies = <LevelEntity>[];
    final commands = <EditCommand>[];
    final occupiedNames = {
      for (final entity in document.entities)
        if (entity.name != null) entity.name!,
    };
    for (final original in originals) {
      final json =
          jsonDecode(jsonEncode(original.toJson())) as Map<String, dynamic>;
      final copy = LevelEntity.fromJson(json);
      final name = original.name?.trim();
      if (name != null && name.isNotEmpty) {
        final base = '$name Copy';
        var candidate = base;
        var suffix = 2;
        while (occupiedNames.contains(candidate)) {
          candidate = '$base $suffix';
          suffix++;
        }
        copy.name = candidate;
        occupiedNames.add(candidate);
      }
      final index = document.entities.indexOf(original);
      final position = geometry.entityPositions[index];
      if (position != null) {
        copy.components['position'] = {
          'x': position.dx + step,
          'y': position.dy + step,
        };
      }
      copies.add(copy);
      commands.add(AddEntityCommand(copy));
    }
    final before = _selectionSnapshot;
    final after = _SelectionSnapshot(entities: copies, primary: copies.last);
    history.execute(
      _SelectionTransitionCommand(
        editor: this,
        command: CompositeCommand(
          copies.length == 1
              ? 'Duplicate entity'
              : 'Duplicate ${copies.length} entities',
          commands,
        ),
        before: before,
        after: after,
      ),
    );
  }
}

class _SelectionSnapshot {
  const _SelectionSnapshot({required this.entities, required this.primary});

  final List<LevelEntity> entities;
  final LevelEntity? primary;
}

class _SelectionTransitionCommand implements EditCommand {
  const _SelectionTransitionCommand({
    required this.editor,
    required this.command,
    required this.before,
    required this.after,
    this.afterApplied,
  });

  final LevelEditor editor;
  final EditCommand command;
  final _SelectionSnapshot before;
  final _SelectionSnapshot after;
  final _SelectionSnapshot Function()? afterApplied;

  @override
  String get label => command.label;

  @override
  void apply(LevelDocument document) {
    command.apply(document);
    editor._restoreSelection(afterApplied?.call() ?? after);
  }

  @override
  void revert(LevelDocument document) {
    command.revert(document);
    editor._restoreSelection(before);
  }
}

class _SetEntityNameCommand implements EditCommand {
  _SetEntityNameCommand(this.entity, this.name);

  final LevelEntity entity;
  final String? name;
  String? _previous;

  @override
  String get label => 'Rename entity';

  @override
  void apply(LevelDocument document) {
    _previous = entity.name;
    entity.name = name;
  }

  @override
  void revert(LevelDocument document) => entity.name = _previous;
}

class _SetEntitiesSceneStateCommand implements EditCommand {
  _SetEntitiesSceneStateCommand({
    required this.editor,
    required this.entities,
    this.visible,
    this.locked,
  }) : assert((visible == null) != (locked == null));

  final LevelEditor editor;
  final List<LevelEntity> entities;
  final bool? visible;
  final bool? locked;
  Map<LevelEntity, bool>? _previous;
  _SelectionSnapshot? _selectionBefore;
  _SelectionSnapshot? _selectionAfter;

  @override
  String get label {
    final state = visible != null
        ? visible!
              ? 'Show'
              : 'Hide'
        : locked!
        ? 'Lock'
        : 'Unlock';
    return '$state ${entities.length} ${entities.length == 1 ? 'entity' : 'entities'}';
  }

  @override
  void apply(LevelDocument document) {
    final firstApply = _previous == null;
    _selectionBefore ??= editor._selectionSnapshot;
    _previous ??= {
      for (final entity in entities)
        entity: visible == null
            ? editor.isEntityLocked(entity)
            : editor.isEntityVisible(entity),
    };
    for (final entity in entities) {
      if (!document.entities.contains(entity)) continue;
      if (visible case final nextVisibility?) {
        editor._applyEntityVisibility(entity, nextVisibility);
      } else if (locked case final nextLock?) {
        editor._applyEntityLock(entity, nextLock);
      }
    }
    if (firstApply) {
      _selectionAfter = editor._selectionSnapshot;
    } else if (_selectionAfter case final selection?) {
      editor._restoreSelection(selection);
    }
  }

  @override
  void revert(LevelDocument document) {
    for (final entry in _previous!.entries) {
      if (!document.entities.contains(entry.key)) continue;
      if (visible != null) {
        editor._applyEntityVisibility(entry.key, entry.value);
      } else {
        editor._applyEntityLock(entry.key, entry.value);
      }
    }
    if (_selectionBefore case final selection?) {
      editor._restoreSelection(selection);
    }
  }
}

class _SpriteResize {
  _SpriteResize({
    required this.entity,
    required this.sprite,
    required this.entityPosition,
    required this.startPoint,
    required this.center,
    required this.regionSize,
    required this.scaleX,
    required this.scaleY,
    required this.rotation,
    required this.horizontal,
    required this.vertical,
  }) : _hadScaleX = sprite.containsKey('scaleX'),
       _hadScaleY = sprite.containsKey('scaleY'),
       _previousPosition = entity.components['position'];

  final LevelEntity entity;
  final Map<String, dynamic> sprite;
  final Offset entityPosition;
  final Offset startPoint;
  final Offset center;
  final Size regionSize;
  final double scaleX;
  final double scaleY;
  final double rotation;
  final int horizontal;
  final int vertical;
  final bool _hadScaleX;
  final bool _hadScaleY;
  final Map<String, dynamic>? _previousPosition;

  void restore() {
    if (_hadScaleX) {
      sprite['scaleX'] = scaleX;
    } else {
      sprite.remove('scaleX');
    }
    if (_hadScaleY) {
      sprite['scaleY'] = scaleY;
    } else {
      sprite.remove('scaleY');
    }
    if (_previousPosition == null) {
      entity.components.remove('position');
    } else {
      entity.components['position'] = _previousPosition;
    }
  }
}
