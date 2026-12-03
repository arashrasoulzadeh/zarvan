import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:zarvan_core/zarvan_core.dart' show Level, LevelDocument;
import 'package:zarvan_ui/zarvan_ui.dart';

import '../level/level_geometry.dart';
import 'studio_project.dart';

/// Project landing workspace shown after opening a game, before any document is
/// sent to its editor.
class ProjectExplorer extends StatelessWidget {
  const ProjectExplorer({
    super.key,
    required this.project,
    required this.levelPaths,
    this.query = '',
    required this.selectedLevel,
    required this.onSelectLevel,
    required this.onOpenLevel,
    required this.onDuplicateLevel,
    required this.onOpenFolder,
  });

  final StudioProject project;
  final List<String> levelPaths;
  final String query;
  final String? selectedLevel;
  final ValueChanged<String> onSelectLevel;
  final ValueChanged<String> onOpenLevel;
  final ValueChanged<String> onDuplicateLevel;
  final ValueChanged<String> onOpenFolder;

  @override
  Widget build(BuildContext context) {
    final needle = query.trim().toLowerCase();
    final levels = [
      for (final path in levelPaths)
        if (needle.isEmpty || path.toLowerCase().contains(needle))
          ?_ProjectLevel.read(project.root, path),
    ];
    final selected = levels.where((level) => level.path == selectedLevel);
    final current = selected.isNotEmpty
        ? selected.first
        : levels.isNotEmpty
        ? levels.first
        : null;
    return LayoutBuilder(
      builder: (context, constraints) {
        final showInspector = constraints.maxWidth >= 700;
        return Row(
          children: [
            Expanded(
              child: _ExplorerMain(
                project: project,
                levels: levels,
                hasLevels: levelPaths.isNotEmpty,
                query: needle,
                selectedPath: current?.path,
                onSelectLevel: onSelectLevel,
                onOpenLevel: onOpenLevel,
                onOpenFolder: onOpenFolder,
              ),
            ),
            if (showInspector) ...[
              VerticalDivider(width: 1, color: Theme.of(context).dividerColor),
              SizedBox(
                width: 258,
                child: _LevelDetails(
                  level: current,
                  onDuplicate: current == null
                      ? null
                      : () => onDuplicateLevel(current.path),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _ExplorerMain extends StatelessWidget {
  const _ExplorerMain({
    required this.project,
    required this.levels,
    required this.hasLevels,
    required this.query,
    required this.selectedPath,
    required this.onSelectLevel,
    required this.onOpenLevel,
    required this.onOpenFolder,
  });

  final StudioProject project;
  final List<_ProjectLevel> levels;
  final bool hasLevels;
  final String query;
  final String? selectedPath;
  final ValueChanged<String> onSelectLevel;
  final ValueChanged<String> onOpenLevel;
  final ValueChanged<String> onOpenFolder;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 22, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _projectName(project.root),
            key: const Key('explorer-project-title'),
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w800,
              letterSpacing: -.5,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            _projectSubtitle(project.root),
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _MetaChip(
                icon: Icons.videogame_asset_outlined,
                label: 'ZARVAN game project',
              ),
              if (Directory(
                p.join(project.root, 'assets', 'levels'),
              ).existsSync())
                _MetaChip(icon: Icons.grid_view_outlined, label: '2D'),
              _MetaChip(
                icon: Icons.schedule_outlined,
                label:
                    'Updated ${_relativeTime(_latestModified(project.root, levels))}',
              ),
            ],
          ),
          const SizedBox(height: 28),
          Row(
            children: [
              Icon(Icons.layers_outlined, color: accent, size: 20),
              const SizedBox(width: 9),
              Text(
                'Levels',
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(width: 8),
              Text(
                '${levels.length}',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (levels.isEmpty && query.isNotEmpty && hasLevels)
            Container(
              height: 112,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Theme.of(context).dividerColor),
              ),
              child: Text('No levels match "$query".'),
            )
          else if (levels.isEmpty)
            const _EmptyLevels()
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth >= 760
                    ? 3
                    : constraints.maxWidth >= 440
                    ? 2
                    : 1;
                return GridView.builder(
                  key: const Key('explorer-levels'),
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: levels.length,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    mainAxisExtent: 180,
                  ),
                  itemBuilder: (context, index) => _LevelCard(
                    level: levels[index],
                    selected: levels[index].path == selectedPath,
                    onSelect: () => onSelectLevel(levels[index].path),
                    onOpen: () => onOpenLevel(levels[index].path),
                  ),
                );
              },
            ),
          const SizedBox(height: 14),
          ExpansionTile(
            key: const Key('explorer-project-files'),
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.only(bottom: 8),
            leading: Icon(Icons.folder_outlined, color: accent, size: 20),
            title: Text(
              'Project files',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            children: [
              _ProjectFolders(root: project.root, onOpenFolder: onOpenFolder),
            ],
          ),
        ],
      ),
    );
  }
}

class _LevelCard extends StatelessWidget {
  const _LevelCard({
    required this.level,
    required this.selected,
    required this.onSelect,
    required this.onOpen,
  });

  final _ProjectLevel level;
  final bool selected;
  final VoidCallback onSelect;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final borderColor = selected
        ? theme.colorScheme.primary
        : theme.dividerColor;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: Key('explorer-level-${level.path}'),
        borderRadius: BorderRadius.circular(10),
        onTap: onSelect,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: borderColor, width: selected ? 2 : 1),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: CustomPaint(
                  painter: _LevelPreviewPainter(level.geometry),
                  child: const SizedBox.expand(),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 5),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        level.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Text(
                      level.mapSize,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                child: SizedBox(
                  height: 40,
                  child: KeyedSubtree(
                    key: Key('explorer-open-${level.path}'),
                    child: context.zarvanUi.button(
                      variant: ZarvanActionVariant.secondary,
                      size: ZarvanActionSize.compact,
                      icon: Icons.open_in_new,
                      onPressed: onOpen,
                      child: const Text('Open level'),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LevelDetails extends StatelessWidget {
  const _LevelDetails({required this.level, required this.onDuplicate});

  final _ProjectLevel? level;
  final VoidCallback? onDuplicate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final level = this.level;
    if (level == null) {
      return Center(
        child: Text(
          'Select a level to see its details.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.image_outlined, color: theme.colorScheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  level.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              height: 112,
              child: CustomPaint(
                painter: _LevelPreviewPainter(level.geometry),
                child: const SizedBox.expand(),
              ),
            ),
          ),
          const SizedBox(height: 18),
          _DetailRow(icon: Icons.folder_outlined, text: level.path),
          const SizedBox(height: 12),
          _DetailRow(icon: Icons.grid_view_outlined, text: level.mapSize),
          const SizedBox(height: 12),
          _DetailRow(
            icon: Icons.widgets_outlined,
            text: '${level.entityCount} entities',
          ),
          const SizedBox(height: 12),
          _DetailRow(
            icon: Icons.schedule_outlined,
            text: 'Modified ${_relativeTime(level.modified)}',
          ),
          const Spacer(),
          KeyedSubtree(
            key: const Key('explorer-duplicate-level'),
            child: context.zarvanUi.button(
              variant: ZarvanActionVariant.secondary,
              icon: Icons.copy_outlined,
              onPressed: onDuplicate,
              child: const Text('Duplicate level'),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProjectFolders extends StatelessWidget {
  const _ProjectFolders({required this.root, required this.onOpenFolder});

  final String root;
  final ValueChanged<String> onOpenFolder;

  static const _folders = [
    ('Assets', 'assets', Icons.folder_outlined),
    ('Scripts', 'lib', Icons.code_outlined),
    ('Graphs', 'graphs', Icons.account_tree_outlined),
    ('Prefabs', 'prefabs', Icons.widgets_outlined),
    ('Tests', 'test', Icons.science_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    final rows = [
      for (final folder in _folders)
        if (Directory(p.join(root, folder.$2)).existsSync()) folder,
    ];
    final theme = Theme.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(7),
      child: context.zarvanUi.surface(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            for (final row in rows)
              KeyedSubtree(
                key: Key('explorer-folder-${row.$2}'),
                child: context.zarvanUi.listRow(
                  leading: Icon(
                    row.$3,
                    color: theme.colorScheme.primary,
                    size: 19,
                  ),
                  title: row.$1,
                  subtitle: '${_fileCount(p.join(root, row.$2))} items',
                  trailing: const Icon(Icons.chevron_right, size: 18),
                  onPressed: () => onOpenFolder(row.$2),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _EmptyLevels extends StatelessWidget {
  const _EmptyLevels();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(22),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      border: Border.all(color: Theme.of(context).dividerColor),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Row(
      children: [
        Icon(
          Icons.layers_clear_outlined,
          size: 30,
          color: Theme.of(context).colorScheme.primary,
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'No levels yet',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 4),
              Text(
                'Create a level to start building your game.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(7),
      border: Border.all(color: Theme.of(context).dividerColor),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          icon,
          size: 14,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: 6),
        Text(label, style: Theme.of(context).textTheme.labelSmall),
      ],
    ),
  );
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(
        icon,
        size: 17,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
      const SizedBox(width: 9),
      Expanded(
        child: Text(
          text,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
    ],
  );
}

class _ProjectLevel {
  const _ProjectLevel({
    required this.path,
    required this.modified,
    required this.entityCount,
    required this.geometry,
  });

  final String path;
  final DateTime modified;
  final int entityCount;
  final LevelGeometry? geometry;

  String get name => p.basenameWithoutExtension(path);

  String get mapSize {
    final map = geometry?.tileMap;
    return map == null
        ? '$entityCount entities'
        : '${map.cols} × ${map.rows} tiles';
  }

  static _ProjectLevel? read(String root, String path) {
    try {
      final file = File(p.join(root, path));
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is! Map || !Level.looksLikeDocument(decoded)) return null;
      final document = LevelDocument.fromJson(decoded.cast<String, dynamic>());
      return _ProjectLevel(
        path: path,
        modified: file.statSync().modified,
        entityCount: document.entities.length,
        geometry: LevelGeometry.of(document),
      );
    } on Object {
      return null;
    }
  }
}

class _LevelPreviewPainter extends CustomPainter {
  const _LevelPreviewPainter(this.geometry);

  final LevelGeometry? geometry;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xff262d46), Color(0xff151923)],
        ).createShader(bounds),
    );
    final gridPaint = Paint()
      ..color = const Color(0x18ffffff)
      ..strokeWidth = 1;
    final stepX = size.width / 12, stepY = size.height / 7;
    for (var x = 0.0; x <= size.width; x += stepX) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (var y = 0.0; y <= size.height; y += stepY) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final geometry = this.geometry;
    if (geometry == null) return;
    final map = geometry.tileMap;
    if (map != null) {
      final worldWidth = map.cols * map.tileWidth;
      final worldHeight = map.rows * map.tileHeight;
      if (worldWidth > 0 && worldHeight > 0) {
        final scale = (size.width * .86 / worldWidth)
            .clamp(0.0, size.height * .78 / worldHeight)
            .toDouble();
        final left = (size.width - worldWidth * scale) / 2;
        final top =
            size.height - map.rows * map.tileHeight * scale - size.height * .1;
        final tilePaint = Paint();
        for (var row = 0; row < map.rows; row++) {
          for (var col = 0; col < map.cols; col++) {
            final id = map.tileAt(col, row);
            if (id == 0) continue;
            tilePaint.color = map.oneWayTileIds.contains(id)
                ? const Color(0xff79c8ef)
                : map.solidTileIds.contains(id)
                ? const Color(0xff74d89e)
                : const Color(0xff9d8cff);
            canvas.drawRect(
              Rect.fromLTWH(
                left + col * map.tileWidth * scale,
                top + row * map.tileHeight * scale,
                map.tileWidth * scale,
                map.tileHeight * scale,
              ).deflate(.3),
              tilePaint,
            );
          }
        }
        final entityPaint = Paint()..color = const Color(0xffffca7a);
        for (final position in geometry.entityPositions.values) {
          final dx = left + (position.dx - geometry.tileOrigin.dx) * scale;
          final dy = top + (position.dy - geometry.tileOrigin.dy) * scale;
          canvas.drawCircle(
            Offset(dx, dy),
            (2.5 * scale).clamp(2.0, 5.0).toDouble(),
            entityPaint,
          );
        }
      }
    } else {
      final points = geometry.entityPositions.values.toList();
      final paint = Paint()..color = const Color(0xff81f0c4);
      for (var i = 0; i < points.length; i++) {
        final x = size.width * ((i + 1) / (points.length + 1));
        canvas.drawCircle(Offset(x, size.height * .62), 4, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_LevelPreviewPainter oldDelegate) =>
      oldDelegate.geometry != geometry;
}

String _projectName(String root) {
  try {
    final pubspec = File(p.join(root, 'pubspec.yaml')).readAsStringSync();
    final match = RegExp(
      r'^name:\s*([^\s#]+)',
      multiLine: true,
    ).firstMatch(pubspec);
    if (match != null) return match.group(1)!.replaceAll('_', ' ');
  } on Object {
    // Folder name is the useful fallback for projects with invalid/missing YAML.
  }
  return p.basename(root);
}

String _projectSubtitle(String root) {
  if (Directory(p.join(root, 'assets', 'levels')).existsSync()) {
    return '2D game project';
  }
  if (File(p.join(root, 'assets', 'idle_game.json')).existsSync()) {
    return 'Idle game project';
  }
  if (File(p.join(root, 'assets', 'game_config.json')).existsSync()) {
    return 'Strategy game project';
  }
  return 'ZARVAN game project';
}

int _fileCount(String path) {
  try {
    return Directory(path).listSync(followLinks: false).length;
  } on Object {
    return 0;
  }
}

DateTime _latestModified(String root, List<_ProjectLevel> levels) {
  if (levels.isNotEmpty) {
    return levels
        .map((level) => level.modified)
        .reduce((a, b) => a.isAfter(b) ? a : b);
  }
  try {
    return File(p.join(root, 'pubspec.yaml')).statSync().modified;
  } on Object {
    return DateTime.fromMillisecondsSinceEpoch(0);
  }
}

String _relativeTime(DateTime date) {
  if (date.millisecondsSinceEpoch == 0) return 'unknown';
  final elapsed = DateTime.now().difference(date);
  if (elapsed.inMinutes < 1) return 'just now';
  if (elapsed.inHours < 1) return '${elapsed.inMinutes} min ago';
  if (elapsed.inDays < 1) return '${elapsed.inHours} hr ago';
  if (elapsed.inDays < 30) return '${elapsed.inDays} days ago';
  return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
}
