import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:zarvan_core/zarvan_core.dart' show LevelEntity;
import 'package:zarvan_studio/studio_ui.dart';

import 'level_editor.dart';
import '../prefs/strings.dart';

/// The level's ordered scene hierarchy with editor-only visibility and lock controls.
class ScenePanel extends StatefulWidget {
  const ScenePanel({
    super.key,
    required this.editor,
    required this.levelName,
    required this.onChanged,
    required this.onAddEntity,
  });

  final LevelEditor editor;
  final String levelName;
  final VoidCallback onChanged;
  final VoidCallback onAddEntity;

  @override
  State<ScenePanel> createState() => _ScenePanelState();
}

class _ScenePanelState extends State<ScenePanel> {
  final Set<String> _collapsedGroups = {};
  final TextEditingController _searchController = TextEditingController();
  LevelEntity? _lastSelected;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _lastSelected = widget.editor.selected;
  }

  @override
  void didUpdateWidget(covariant ScenePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    final selected = widget.editor.selected;
    if (!identical(selected, _lastSelected)) {
      _lastSelected = selected;
      if (selected != null) _collapsedGroups.remove(_groupFor(selected));
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final entities = widget.editor.document.entities;
    final query = _query.trim().toLowerCase();
    final groups = <String, List<int>>{};
    for (var index = 0; index < entities.length; index++) {
      final entity = entities[index];
      final group = _groupFor(entity);
      (groups[group] ??= []).add(index);
    }
    const groupOrder = [
      'Camera',
      'Player',
      'Terrain',
      'Platforms',
      'Enemies',
      'Objects',
    ];
    final visibleIndices = <String, List<int>>{};
    for (final group in groupOrder) {
      final indices = groups[group];
      if (indices == null) continue;
      final groupMatches =
          query.isNotEmpty && _groupLabel(group).toLowerCase().contains(query);
      final matching = query.isEmpty || groupMatches
          ? indices
          : indices
                .where((index) => _matchesEntity(entities[index], index, query))
                .toList();
      if (matching.isNotEmpty) visibleIndices[group] = matching;
    }
    final rows = <({String group, int? entityIndex})>[];
    for (final group in groupOrder) {
      final matching = visibleIndices[group];
      if (matching == null) continue;
      rows.add((group: group, entityIndex: null));
      if (query.isNotEmpty || !_collapsedGroups.contains(group)) {
        for (final index in matching) {
          rows.add((group: group, entityIndex: index));
        }
      }
    }
    final showEmptyLevel = entities.isEmpty;
    final showNoMatches = query.isNotEmpty && visibleIndices.isEmpty;
    return Column(
      key: const Key('scene-panel'),
      children: [
        context.zarvanUi.listRow(
          leading: const Icon(Icons.movie_outlined, size: 18),
          title: widget.levelName,
          subtitle: StudioStrings.t('level.objectCount', {
            'count': entities.length,
          }),
          trailing: KeyedSubtree(
            key: const Key('scene-add-entity'),
            child: context.zarvanUi.iconButton(
              tooltip: StudioStrings.t('level.addObject'),
              onPressed: widget.onAddEntity,
              icon: Icons.add,
            ),
          ),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(8, 6, 8, 6),
          child: Row(
            children: [
              Expanded(
                child: context.zarvanUi.textField(
                  key: const Key('scene-search'),
                  hintText: StudioStrings.t('level.sceneSearch'),
                  prefixIcon: Icons.search,
                  controller: _searchController,
                  onChanged: (value) => setState(() => _query = value),
                ),
              ),
              if (_query.isNotEmpty)
                KeyedSubtree(
                  key: const Key('scene-search-clear'),
                  child: context.zarvanUi.iconButton(
                    tooltip: StudioStrings.t('common.clear'),
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _query = '');
                    },
                    icon: Icons.close,
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            key: const Key('scene-entity-list'),
            itemCount: showEmptyLevel || showNoMatches ? 1 : rows.length,
            itemBuilder: (context, rowIndex) {
              if (showEmptyLevel) {
                return Padding(
                  padding: const EdgeInsets.all(16),
                  child: Center(
                    child: Text(StudioStrings.t('level.sceneEmpty')),
                  ),
                );
              }
              if (showNoMatches) {
                return Padding(
                  padding: const EdgeInsets.all(16),
                  child: Center(
                    child: Text(StudioStrings.t('level.sceneNoMatches')),
                  ),
                );
              }
              final row = rows[rowIndex];
              final indices = groups[row.group]!;
              final entityIndex = row.entityIndex;
              if (entityIndex == null) {
                return _sceneGroup(
                  context,
                  name: row.group,
                  indices: indices,
                  forceExpanded: query.isNotEmpty,
                );
              }
              return Padding(
                padding: const EdgeInsetsDirectional.only(start: 14),
                child: _entityRow(
                  context,
                  entity: entities[entityIndex],
                  index: entityIndex,
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _sceneGroup(
    BuildContext context, {
    required String name,
    required List<int> indices,
    bool forceExpanded = false,
  }) {
    final expanded = forceExpanded || !_collapsedGroups.contains(name);
    final members = [
      for (final index in indices) widget.editor.document.entities[index],
    ];
    final visibleCount = members.where(widget.editor.isEntityVisible).length;
    final lockedCount = members.where(widget.editor.isEntityLocked).length;
    final allVisible = visibleCount == members.length;
    final allHidden = visibleCount == 0;
    final allLocked = lockedCount == members.length;
    return KeyedSubtree(
      key: Key('scene-group-$name'),
      child: context.zarvanUi.listRow(
        leading: Icon(
          expanded ? Icons.folder_open_outlined : Icons.folder_outlined,
          size: 17,
        ),
        title: _groupLabel(name),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${indices.length}',
              style: Theme.of(context).textTheme.labelSmall,
            ),
            KeyedSubtree(
              key: Key('scene-group-visibility-$name'),
              child: context.zarvanUi.iconButton(
                tooltip: StudioStrings.t(
                  allVisible
                      ? 'level.sceneGroup.hide'
                      : allHidden
                      ? 'level.sceneGroup.show'
                      : 'level.sceneGroup.showAll',
                  {'group': _groupLabel(name)},
                ),
                size: ZarvanActionSize.compact,
                onPressed: () {
                  widget.editor.setEntitiesVisible(members, !allVisible);
                  widget.onChanged();
                },
                icon: allHidden
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
              ),
            ),
            KeyedSubtree(
              key: Key('scene-group-lock-$name'),
              child: context.zarvanUi.iconButton(
                tooltip: StudioStrings.t(
                  allLocked
                      ? 'level.sceneGroup.unlock'
                      : 'level.sceneGroup.lock',
                  {'group': _groupLabel(name)},
                ),
                size: ZarvanActionSize.compact,
                onPressed: () {
                  widget.editor.setEntitiesLocked(members, !allLocked);
                  widget.onChanged();
                },
                icon: allLocked ? Icons.lock_outline : Icons.lock_open_outlined,
              ),
            ),
            Icon(
              expanded
                  ? Icons.expand_more
                  : StudioStrings.isRtl
                  ? Icons.chevron_left
                  : Icons.chevron_right,
              size: 18,
            ),
          ],
        ),
        onPressed: forceExpanded
            ? null
            : () => setState(() {
                if (expanded) {
                  _collapsedGroups.add(name);
                } else {
                  _collapsedGroups.remove(name);
                }
              }),
      ),
    );
  }

  Widget _entityRow(
    BuildContext context, {
    required LevelEntity entity,
    required int index,
  }) {
    final selected = widget.editor.isEntitySelected(entity);
    final visible = widget.editor.isEntityVisible(entity);
    final locked = widget.editor.isEntityLocked(entity);
    final name = entity.name?.trim().isNotEmpty == true
        ? entity.name!.trim()
        : StudioStrings.t('level.defaultEntityName', {'count': index + 1});
    return KeyedSubtree(
      key: Key('scene-entity-$index'),
      child: context.zarvanUi.listRow(
        leading: Icon(_iconFor(entity), size: 17),
        title: name,
        selected: selected,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            KeyedSubtree(
              key: Key('scene-entity-visibility-$index'),
              child: context.zarvanUi.iconButton(
                tooltip: StudioStrings.t(
                  visible
                      ? 'level.entityVisibility.hide'
                      : 'level.entityVisibility.show',
                ),
                size: ZarvanActionSize.compact,
                onPressed: () {
                  widget.editor.setEntityVisible(entity, !visible);
                  widget.onChanged();
                },
                icon: visible
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
              ),
            ),
            KeyedSubtree(
              key: Key('scene-entity-lock-$index'),
              child: context.zarvanUi.iconButton(
                tooltip: StudioStrings.t(
                  locked ? 'level.entityLock.unlock' : 'level.entityLock.lock',
                ),
                size: ZarvanActionSize.compact,
                onPressed: () {
                  widget.editor.setEntityLocked(entity, !locked);
                  widget.onChanged();
                },
                icon: locked ? Icons.lock_outline : Icons.lock_open_outlined,
              ),
            ),
          ],
        ),
        onPressed: () {
          final keys = HardwareKeyboard.instance.logicalKeysPressed;
          final additive =
              keys.contains(LogicalKeyboardKey.shiftLeft) ||
              keys.contains(LogicalKeyboardKey.shiftRight);
          widget.editor.selectIndex(index, additive: additive);
          widget.onChanged();
        },
      ),
    );
  }

  IconData _iconFor(LevelEntity entity) {
    final components = entity.components;
    if (components.containsKey('camera')) return Icons.videocam_outlined;
    if (components.containsKey('tileMap')) return Icons.grid_view_outlined;
    if (components.containsKey('sprite')) return Icons.image_outlined;
    if (components.containsKey('collider')) return Icons.crop_square;
    return Icons.circle_outlined;
  }

  String _groupLabel(String group) =>
      StudioStrings.t('level.sceneGroup.${group.toLowerCase()}');

  bool _matchesEntity(LevelEntity entity, int index, String query) {
    final name = entity.name?.trim().toLowerCase() ?? '';
    if (name.contains(query) || '${index + 1}'.contains(query)) return true;
    return entity.components.keys.any(
      (component) => component.toLowerCase().contains(query),
    );
  }

  String _groupFor(LevelEntity entity) {
    final components = entity.components;
    if (components.containsKey('camera')) return 'Camera';
    if (components.containsKey('tileMap')) return 'Terrain';
    final normalizedName = entity.name?.trim().toLowerCase();
    if (components.containsKey('platformerController') ||
        normalizedName == 'player') {
      return 'Player';
    }
    if (components.containsKey('enemyCombat') ||
        normalizedName?.contains('enemy') == true) {
      return 'Enemies';
    }
    if (components.containsKey('platformBody')) return 'Platforms';
    return 'Objects';
  }
}
