import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:zarvan_core/zarvan_core.dart' show LevelEntity, TileMap;
import 'package:zarvan_flutter/zarvan_flutter.dart' show SpriteAtlas;

import '../assets/asset_index.dart';
import 'level_editor.dart';

/// Loads the project's atlases and draws authored sprites in the level canvas.
/// A level without usable atlas data still opens with clear editor markers.
class LevelCanvasView extends StatefulWidget {
  const LevelCanvasView({
    super.key,
    required this.size,
    required this.editor,
    required this.projectRoot,
    required this.assets,
  });

  final Size size;
  final LevelEditor editor;
  final String? projectRoot;
  final AssetIndex? assets;

  @override
  State<LevelCanvasView> createState() => _LevelCanvasViewState();
}

class _LevelCanvasViewState extends State<LevelCanvasView> {
  Map<String, SpriteAtlas> _atlases = {};
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    _loadAtlases();
  }

  @override
  void didUpdateWidget(covariant LevelCanvasView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.projectRoot != widget.projectRoot ||
        !identical(oldWidget.assets, widget.assets)) {
      _loadAtlases();
    }
  }

  Future<void> _loadAtlases() async {
    final generation = ++_loadGeneration;
    final root = widget.projectRoot;
    final assets = widget.assets;
    if (root == null || assets == null || assets.atlases.isEmpty) {
      final previous = _atlases;
      widget.editor.spriteRegionSizes = {};
      if (mounted) setState(() => _atlases = {});
      _disposeAtlases(previous);
      return;
    }

    final loaded = <String, SpriteAtlas>{};
    for (final atlas in assets.atlases) {
      try {
        final manifestText = await File(
          p.join(root, atlas.manifest),
        ).readAsString();
        final manifest = jsonDecode(manifestText);
        if (manifest is! Map<String, dynamic>) continue;
        final bytes = await File(p.join(root, atlas.image)).readAsBytes();
        final codec = await ui.instantiateImageCodec(bytes);
        ui.Image? decodedImage;
        try {
          final frame = await codec.getNextFrame();
          decodedImage = frame.image;
          loaded[atlas.id] = SpriteAtlas.fromManifest(decodedImage, manifest);
          decodedImage = null;
        } finally {
          codec.dispose();
          decodedImage?.dispose();
        }
      } on Object {
        // A missing or malformed atlas falls back to editor markers for its sprites.
      }
      if (generation != _loadGeneration) {
        _disposeAtlases(loaded);
        return;
      }
    }
    if (!mounted || generation != _loadGeneration) {
      _disposeAtlases(loaded);
      return;
    }
    final previous = _atlases;
    widget.editor.spriteRegionSizes = {
      for (final atlas in loaded.entries)
        for (final region in atlas.value.regions.entries)
          '${atlas.key}::${region.key}': Size(
            region.value.width,
            region.value.height,
          ),
    };
    setState(() => _atlases = loaded);
    _disposeAtlases(previous);
  }

  void _disposeAtlases(Map<String, SpriteAtlas> atlases) {
    for (final atlas in atlases.values) {
      atlas.image.dispose();
    }
  }

  @override
  void dispose() {
    _loadGeneration++;
    _disposeAtlases(_atlases);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: widget.size,
    painter: LevelCanvasPainter(editor: widget.editor, atlases: _atlases),
  );
}

/// Paints atlas-backed sprites, tile-map regions, grid, and selection handles.
/// Coordinates stay in the level's world units so gestures and rendering share
/// the same geometry.
class LevelCanvasPainter extends CustomPainter {
  LevelCanvasPainter({required this.editor, required this.atlases});

  final LevelEditor editor;
  final Map<String, SpriteAtlas> atlases;

  static const _background = Color(0xFF171A24);
  static const _solid = Color(0xFF8A8A94);
  static const _oneWay = Color(0xFF6FA8DC);
  static const _marker = Color(0xFFE0474C);
  static const _grid = Color(0x22FFFFFF);
  static const _selection = Color(0xFF46E5C4);
  static const _marqueeFill = Color(0x2246E5C4);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = _background);
    final geometry = editor.geometry;
    final commands = <_CanvasDrawCommand>[];
    var parallaxOrder = 0;
    var entityOrder = 1000;
    final map = geometry.tileMap;
    final mapEntity = _tileMapEntity();
    final mapOrigin = mapEntity == null
        ? geometry.tileOrigin
        : editor.displayPositionOf(mapEntity) ?? geometry.tileOrigin;
    if (editor.showTiles && map != null) {
      commands.add(
        _CanvasDrawCommand(
          map.zIndex,
          500,
          (canvas) => _paintTileMap(canvas, map, mapOrigin),
        ),
      );
    }
    final selections = <_SelectionBounds>[];
    if (editor.showEntities) {
      for (var index = 0; index < editor.document.entities.length; index++) {
        final entity = editor.document.entities[index];
        if (!editor.isEntityVisible(entity)) continue;
        final position = editor.displayPositionAt(index);
        if (position == null) continue;
        final parallax = entity.components['parallaxLayer'];
        final parallaxAtlasId = parallax?['atlasId'];
        final parallaxRegionName = parallax?['region'];
        final parallaxAtlas = parallaxAtlasId is String
            ? atlases[parallaxAtlasId]
            : null;
        final parallaxRegion =
            parallaxAtlas != null && parallaxRegionName is String
            ? parallaxAtlas.regions[parallaxRegionName]
            : null;
        if (parallaxAtlas != null && parallaxRegion != null) {
          commands.add(
            _CanvasDrawCommand(
              _readInt(parallax?['zIndex']),
              parallaxOrder++,
              (canvas) => _paintParallaxLayer(
                canvas,
                size,
                parallaxAtlas,
                parallaxRegion,
                position,
                tileX: parallax?['tileX'] != false,
                tileY: parallax?['tileY'] == true,
                fitHeight: parallax?['fitHeight'] == true,
              ),
            ),
          );
        }
        final sprite = entity.components['sprite'];
        final atlasId = sprite?['atlasId'];
        final regionName = sprite?['region'];
        final atlas = atlasId is String ? atlases[atlasId] : null;
        final region = atlas != null && regionName is String
            ? atlas.regions[regionName]
            : null;
        final isSelected = editor.isEntitySelected(entity);
        final zIndex = _readInt(sprite?['zIndex']);
        if (atlas != null && region != null) {
          final scaleX = _readDouble(sprite?['scaleX'], 1);
          final scaleY = _readDouble(sprite?['scaleY'], 1);
          final offset = Offset(
            _readDouble(sprite?['offsetX'], 0) * scaleX,
            _readDouble(sprite?['offsetY'], 0) * scaleY,
          );
          final rotation = _readDouble(sprite?['rotation'], 0);
          commands.add(
            _CanvasDrawCommand(
              zIndex,
              entityOrder++,
              (canvas) => _paintSprite(
                canvas,
                atlas,
                region,
                position + offset,
                scaleX,
                scaleY,
                rotation,
                sprite?['tintArgb'],
              ),
            ),
          );
          if (isSelected) {
            selections.add(
              _SelectionBounds(
                position: position + offset,
                size: Size(
                  region.width * scaleX.abs(),
                  region.height * scaleY.abs(),
                ),
                rotation: rotation,
                showHandles:
                    editor.selectionCount == 1 &&
                    !editor.isEntityLocked(entity),
              ),
            );
          }
        } else {
          commands.add(
            _CanvasDrawCommand(zIndex, entityOrder++, (canvas) {
              if (parallaxRegion == null) {
                _paintEntityMarker(canvas, position, isSelected);
              }
            }),
          );
          if (isSelected) {
            selections.add(
              _SelectionBounds(
                position: position,
                size: const Size(24, 24),
                rotation: 0,
                showHandles: false,
              ),
            );
          }
        }
      }
    }
    commands.sort((a, b) {
      final byLayer = a.zIndex.compareTo(b.zIndex);
      return byLayer != 0 ? byLayer : a.order.compareTo(b.order);
    });
    for (final command in commands) {
      command.paint(canvas);
    }
    if (editor.gridVisible) _paintGrid(canvas, size);
    final marquee = editor.marqueeRect;
    if (marquee != null) {
      canvas.drawRect(marquee, Paint()..color = _marqueeFill);
      canvas.drawRect(
        marquee,
        Paint()
          ..color = _selection
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
    }

    if (editor.showTiles &&
        mapEntity != null &&
        editor.isEntitySelected(mapEntity)) {
      final currentMap = geometry.tileMap;
      if (currentMap != null) {
        selections.add(
          _SelectionBounds(
            position:
                mapOrigin +
                Offset(
                  currentMap.cols * currentMap.tileWidth / 2,
                  currentMap.rows * currentMap.tileHeight / 2,
                ),
            size: Size(
              currentMap.cols * currentMap.tileWidth,
              currentMap.rows * currentMap.tileHeight,
            ),
            rotation: 0,
            showHandles: false,
          ),
        );
      }
    }
    for (final selection in selections) {
      _paintSelection(canvas, selection);
    }
  }

  LevelEntity? _tileMapEntity() {
    for (final entity in editor.document.entities) {
      if (entity.components.containsKey('tileMap')) return entity;
    }
    return null;
  }

  void _paintGrid(Canvas canvas, Size size) {
    final step = editor.gridSize;
    if (step <= 0) return;
    final paint = Paint()
      ..color = _grid
      ..strokeWidth = 1;
    for (var x = 0.0; x <= size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (var y = 0.0; y <= size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  void _paintTileMap(Canvas canvas, TileMap map, Offset origin) {
    final atlas = map.atlasId == null ? null : atlases[map.atlasId];
    _paintTileLayer(
      canvas,
      map,
      origin,
      map.backgroundTiles,
      atlas,
      useCollisionFallback: false,
    );
    _paintTileLayer(
      canvas,
      map,
      origin,
      map.tiles,
      atlas,
      useCollisionFallback: true,
    );
    _paintTileLayer(
      canvas,
      map,
      origin,
      map.foregroundTiles,
      atlas,
      useCollisionFallback: false,
    );
  }

  void _paintTileLayer(
    Canvas canvas,
    TileMap map,
    Offset origin,
    List<int>? tiles,
    SpriteAtlas? atlas, {
    required bool useCollisionFallback,
  }) {
    if (tiles == null) return;
    final spritePaint = Paint()..filterQuality = FilterQuality.none;
    final solidPaint = Paint()..color = _solid;
    final oneWayPaint = Paint()..color = _oneWay;
    for (var row = 0; row < map.rows; row++) {
      for (var col = 0; col < map.cols; col++) {
        final rawId = tiles[row * map.cols + col];
        if (rawId == 0) continue;
        final id = map.currentTileId(rawId);
        final regionName = map.regionByTileId[id] ?? map.regionByTileId[rawId];
        final region = regionName == null ? null : atlas?.regions[regionName];
        final destination = Rect.fromLTWH(
          origin.dx + col * map.tileWidth,
          origin.dy + row * map.tileHeight,
          map.tileWidth,
          map.tileHeight,
        );
        if (atlas != null && region != null) {
          canvas.drawImageRect(
            atlas.image,
            region,
            destination,
            spritePaint,
          );
        } else if (useCollisionFallback) {
          final paint = map.solidTileIds.contains(rawId)
              ? solidPaint
              : map.oneWayTileIds.contains(rawId)
              ? oneWayPaint
              : null;
          if (paint != null) canvas.drawRect(destination, paint);
        }
      }
    }
  }

  void _paintSprite(
    Canvas canvas,
    SpriteAtlas atlas,
    Rect region,
    Offset position,
    double scaleX,
    double scaleY,
    double rotation,
    Object? tint,
  ) {
    canvas.save();
    canvas.translate(position.dx, position.dy);
    if (rotation != 0) canvas.rotate(rotation);
    canvas.scale(scaleX, scaleY);
    final paint = Paint()..filterQuality = FilterQuality.none;
    if (tint is int) {
      paint.colorFilter = ColorFilter.mode(Color(tint), BlendMode.modulate);
    }
    canvas.drawImageRect(
      atlas.image,
      region,
      Rect.fromCenter(
        center: Offset.zero,
        width: region.width,
        height: region.height,
      ),
      paint,
    );
    canvas.restore();
  }

  void _paintParallaxLayer(
    Canvas canvas,
    Size size,
    SpriteAtlas atlas,
    Rect region,
    Offset position, {
    required bool tileX,
    required bool tileY,
    required bool fitHeight,
  }) {
    final tileWidth = region.width;
    final tileHeight = fitHeight ? size.height : region.height;
    if (tileWidth <= 0 || tileHeight <= 0) return;
    final top = fitHeight ? 0.0 : position.dy;
    final left = tileX ? position.dx % tileWidth : position.dx;
    final startX = tileX && left > 0 ? left - tileWidth : left;
    final startY = tileY && !fitHeight ? position.dy % tileHeight : top;
    final drawX = <double>[];
    if (tileX) {
      for (var x = startX; x < size.width; x += tileWidth) {
        drawX.add(x);
      }
    } else {
      drawX.add(position.dx);
    }
    final drawY = <double>[];
    if (tileY && !fitHeight) {
      for (var y = startY; y < size.height; y += tileHeight) {
        drawY.add(y);
      }
    } else {
      drawY.add(top);
    }
    final paint = Paint()..filterQuality = FilterQuality.none;
    for (final y in drawY) {
      for (final x in drawX) {
        canvas.drawImageRect(
          atlas.image,
          region,
          Rect.fromLTWH(x, y, tileWidth, tileHeight),
          paint,
        );
      }
    }
  }

  void _paintEntityMarker(Canvas canvas, Offset position, bool selected) {
    canvas.drawCircle(
      position,
      selected ? 7 : 5,
      Paint()..color = selected ? _selection : _marker,
    );
  }

  void _paintSelection(Canvas canvas, _SelectionBounds selection) {
    final rect = Rect.fromCenter(
      center: Offset.zero,
      width: selection.size.width,
      height: selection.size.height,
    );
    canvas.save();
    canvas.translate(selection.position.dx, selection.position.dy);
    if (selection.rotation != 0) canvas.rotate(selection.rotation);
    canvas.drawRect(
      rect,
      Paint()
        ..color = _selection
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    if (!selection.showHandles) {
      canvas.restore();
      return;
    }
    for (final point in [
      rect.topLeft,
      rect.topCenter,
      rect.topRight,
      rect.centerLeft,
      rect.centerRight,
      rect.bottomLeft,
      rect.bottomCenter,
      rect.bottomRight,
    ]) {
      final handle = Rect.fromCenter(center: point, width: 7, height: 7);
      canvas.drawRect(handle.inflate(1), Paint()..color = Colors.white);
      canvas.drawRect(handle, Paint()..color = _selection);
    }
    canvas.restore();
  }

  static int _readInt(Object? value) => value is num ? value.toInt() : 0;
  static double _readDouble(Object? value, double fallback) =>
      value is num ? value.toDouble() : fallback;

  @override
  bool shouldRepaint(LevelCanvasPainter old) => true;
}

class _CanvasDrawCommand {
  const _CanvasDrawCommand(this.zIndex, this.order, this.paint);

  final int zIndex;
  final int order;
  final void Function(Canvas canvas) paint;
}

class _SelectionBounds {
  const _SelectionBounds({
    required this.position,
    required this.size,
    required this.rotation,
    required this.showHandles,
  });

  final Offset position;
  final Size size;
  final double rotation;
  final bool showHandles;
}
