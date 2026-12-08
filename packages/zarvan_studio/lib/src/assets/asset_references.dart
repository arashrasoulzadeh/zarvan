import 'package:zarvan_core/zarvan_core.dart';

/// Finds level references to sprites and atlases that don't exist: a `sprite` whose
/// `atlasId` isn't a declared atlas or whose `region` isn't in it, and a `tileMap`
/// whose `atlasId` or per-tile regions are missing.
///
/// This is separate from `LevelValidator`, which is schema-only and knows nothing of
/// the project's art. The issues use the same `LevelIssue` type so the problems panel
/// shows them like any other and a click selects the offending entity ("jump to
/// reference").
///
/// [atlasRegions] maps each declared atlas id to its sprite names; null means the
/// project declares none, in which case there is nothing to check against and the
/// result is empty rather than a wall of false errors.
List<LevelIssue> checkAssetReferences(
  LevelDocument document,
  Map<String, Set<String>>? atlasRegions,
) {
  if (atlasRegions == null) return const [];
  final issues = <LevelIssue>[];

  LevelIssue error(
    int index,
    LevelEntity e,
    String component,
    String message,
  ) => LevelIssue(
    entityIndex: index,
    entityName: e.name,
    component: component,
    message: message,
    severity: IssueSeverity.error,
  );

  void check(
    int index,
    LevelEntity e,
    String component,
    String? atlasId,
    Iterable<String> regions, {
    String atlasField = 'atlasId',
    String regionField = 'region',
  }) {
    if (atlasId == null || atlasId.isEmpty) return;
    final known = atlasRegions[atlasId];
    if (known == null) {
      issues.add(
        error(
          index,
          e,
          component,
          '$atlasField: atlas "$atlasId" is not declared in assets/studio_atlases.json',
        ),
      );
      return;
    }
    for (final region in regions) {
      if (region.isEmpty) continue;
      if (!known.contains(region)) {
        issues.add(
          error(
            index,
            e,
            component,
            '$regionField: atlas "$atlasId" has no sprite named "$region"',
          ),
        );
      }
    }
  }

  for (var i = 0; i < document.entities.length; i++) {
    final e = document.entities[i];
    final sprite = e.components['sprite'];
    if (sprite != null) {
      check(i, e, 'sprite', sprite['atlasId'] as String?, [
        if (sprite['region'] is String) sprite['region'] as String,
      ]);
      if (sprite['normalAtlasId'] is String) {
        check(
          i,
          e,
          'sprite',
          sprite['normalAtlasId'] as String,
          [if (sprite['region'] is String) sprite['region'] as String],
          atlasField: 'normalAtlasId',
          regionField: 'normalAtlasId',
        );
      }
    }
    final map = e.components['tileMap'];
    if (map != null) {
      final regions = map['regionByTileId'];
      check(
        i,
        e,
        'tileMap',
        map['atlasId'] as String?,
        [
          if (regions is Map)
            for (final v in regions.values)
              if (v is String) v,
        ],
        regionField: 'regionByTileId',
      );
    }
    final parallax = e.components['parallaxLayer'];
    if (parallax != null) {
      check(i, e, 'parallaxLayer', parallax['atlasId'] as String?, [
        if (parallax['region'] is String) parallax['region'] as String,
      ]);
    }
    final nineSlice = e.components['nineSliceSprite'];
    if (nineSlice != null) {
      check(i, e, 'nineSliceSprite', nineSlice['atlasId'] as String?, [
        if (nineSlice['region'] is String) nineSlice['region'] as String,
      ]);
    }
    final transition = e.components['animationTransition'];
    if (transition != null) {
      check(
        i,
        e,
        'animationTransition',
        transition['atlasId'] as String?,
        [
          if (transition['fromRegion'] is String)
            transition['fromRegion'] as String,
        ],
        regionField: 'fromRegion',
      );
      if (transition['toRegion'] is String) {
        final atlasId = transition['atlasId'] as String?;
        if (atlasId != null && atlasRegions.containsKey(atlasId)) {
          check(
            i,
            e,
            'animationTransition',
            atlasId,
            [transition['toRegion'] as String],
            regionField: 'toRegion',
          );
        }
      }
    }
    final weapon = e.components['weapon'];
    if (weapon != null) {
      check(
        i,
        e,
        'weapon',
        weapon['atlasId'] as String?,
        [
          if (weapon['spriteRegion'] is String)
            weapon['spriteRegion'] as String,
        ],
        regionField: 'spriteRegion',
      );
    }
    final spriteStates = e.components['spriteStates'];
    if (spriteStates != null && spriteStates['clips'] is Map) {
      final clips = spriteStates['clips'] as Map;
      for (final clip in clips.values) {
        if (clip is! Map) continue;
        final frames = clip['frameRegions'];
        check(
          i,
          e,
          'spriteStates',
          clip['atlasId'] as String?,
          [
            if (frames is List)
              for (final f in frames)
                if (f is String) f,
          ],
          atlasField: 'clips',
          regionField: 'clips',
        );
      }
    }
    final dialogue = e.components['dialogueGraph'];
    if (dialogue != null && dialogue['nodes'] is Map) {
      final nodes = dialogue['nodes'] as Map;
      for (final node in nodes.values) {
        if (node is! Map) continue;
        check(
          i,
          e,
          'dialogueGraph',
          node['portraitAtlasId'] as String?,
          [
            if (node['portraitRegion'] is String)
              node['portraitRegion'] as String,
          ],
          atlasField: 'nodes',
          regionField: 'nodes',
        );
      }
    }
  }
  return issues;
}
