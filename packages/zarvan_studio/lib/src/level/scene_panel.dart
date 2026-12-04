import 'package:flutter/material.dart';
import 'package:zarvan_core/zarvan_core.dart' show LevelEntity;
import 'package:zarvan_ui/zarvan_ui.dart';

import 'level_editor.dart';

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
  LevelEntity? _lastSelected;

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
  Widget build(BuildContext context) {
    final entities = widget.editor.document.entities;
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
    return Column(
      key: const Key('scene-panel'),
      children: [
        context.zarvanUi.listRow(
          leading: const Icon(Icons.movie_outlined, size: 18),
          title: widget.levelName,
          subtitle: '${entities.length} objects',
          trailing: KeyedSubtree(
            key: const Key('scene-add-entity'),
            child: context.zarvanUi.iconButton(
              tooltip: 'Add object',
              onPressed: widget.onAddEntity,
              icon: Icons.add,
            ),
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: ListView(
            key: const Key('scene-entity-list'),
            children: [
              for (final group in groupOrder)
                if (groups[group] case final indices?)
                  _sceneGroup(
                    context,
                    name: group,
                    indices: indices,
                    entities: entities,
                  ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _sceneGroup(
    BuildContext context, {
    required String name,
    required List<int> indices,
    required List<LevelEntity> entities,
  }) {
    final expanded = !_collapsedGroups.contains(name);
    final members = [for (final index in indices) entities[index]];
    final visibleCount = members.where(widget.editor.isEntityVisible).length;
    final lockedCount = members.where(widget.editor.isEntityLocked).length;
    final allVisible = visibleCount == members.length;
    final allHidden = visibleCount == 0;
    final allLocked = lockedCount == members.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KeyedSubtree(
          key: Key('scene-group-$name'),
          child: context.zarvanUi.listRow(
            leading: Icon(
              expanded ? Icons.folder_open_outlined : Icons.folder_outlined,
              size: 17,
            ),
            title: name,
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
                    tooltip: allVisible
                        ? 'Hide $name'
                        : allHidden
                        ? 'Show $name'
                        : 'Show all $name',
                    size: ZarvanActionSize.compact,
                    onPressed: () {
                      for (final entity in members) {
                        widget.editor.setEntityVisible(entity, !allVisible);
                      }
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
                    tooltip: allLocked ? 'Unlock $name' : 'Lock $name',
                    size: ZarvanActionSize.compact,
                    onPressed: () {
                      for (final entity in members) {
                        widget.editor.setEntityLocked(entity, !allLocked);
                      }
                      widget.onChanged();
                    },
                    icon: allLocked
                        ? Icons.lock_outline
                        : Icons.lock_open_outlined,
                  ),
                ),
                Icon(
                  expanded ? Icons.expand_more : Icons.chevron_right,
                  size: 18,
                ),
              ],
            ),
            onPressed: () => setState(() {
              if (expanded) {
                _collapsedGroups.add(name);
              } else {
                _collapsedGroups.remove(name);
              }
            }),
          ),
        ),
        if (expanded)
          for (final index in indices)
            Padding(
              padding: const EdgeInsets.only(left: 14),
              child: _entityRow(context, entity: entities[index], index: index),
            ),
      ],
    );
  }

  Widget _entityRow(
    BuildContext context, {
    required LevelEntity entity,
    required int index,
  }) {
    final selected = identical(widget.editor.selected, entity);
    final visible = widget.editor.isEntityVisible(entity);
    final locked = widget.editor.isEntityLocked(entity);
    final name = entity.name?.trim().isNotEmpty == true
        ? entity.name!.trim()
        : 'Entity ${index + 1}';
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
                tooltip: visible ? 'Hide entity' : 'Show entity',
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
                tooltip: locked ? 'Unlock entity' : 'Lock entity',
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
          widget.editor.selectIndex(index);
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

  String _groupFor(LevelEntity entity) {
    final components = entity.components;
    if (components.containsKey('camera')) return 'Camera';
    if (components.containsKey('tileMap')) return 'Terrain';
    if (components.containsKey('platformBody')) return 'Platforms';
    if (components.containsKey('enemyCombat') ||
        entity.name?.toLowerCase().contains('enemy') == true) {
      return 'Enemies';
    }
    if (components.containsKey('platformerController') ||
        entity.name?.toLowerCase() == 'player') {
      return 'Player';
    }
    return 'Objects';
  }
}
