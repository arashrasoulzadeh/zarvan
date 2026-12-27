import 'dart:convert';

import 'package:flutter/material.dart' hide Action, Velocity;
import 'package:flutter/services.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart' hide Text;
import 'package:zarvan_physics/zarvan_physics.dart';

import 'showcase_catalog.dart';

/// Performance metrics ring buffer for the live sparkline profiler.
class ShowcasePerfBuffer {
  ShowcasePerfBuffer({this.capacity = 90});
  final int capacity;
  final List<double> samples = <double>[];

  void record(double paintMs) {
    samples.add(paintMs);
    if (samples.length > capacity) samples.removeAt(0);
  }

  void clear() => samples.clear();

  double get avg {
    if (samples.isEmpty) return 0;
    var sum = 0.0;
    for (final v in samples) {
      sum += v;
    }
    return sum / samples.length;
  }

  double get max {
    if (samples.isEmpty) return 0;
    var best = 0.0;
    for (final v in samples) {
      if (v > best) best = v;
    }
    return best;
  }

  double get p95 {
    if (samples.isEmpty) return 0;
    final sorted = List<double>.from(samples)..sort();
    final idx = ((sorted.length - 1) * 0.95).floor();
    return sorted[idx];
  }
}

/// Live Debugger & Performance Profiler shared across all 30 showcase scenes.
///
/// Layout (from top to bottom):
/// 1. Tabbed inspector/settings (`Controls`, `Entities`, `JSON`)
/// 2. Always-visible `Perf` sparkline panel
/// 3. Always-visible `Stats` panel directly beneath `Perf`
class ShowcaseDebuggerPanel extends StatelessWidget {
  const ShowcaseDebuggerPanel({
    super.key,
    required this.tier,
    required this.viewport,
    required this.activeScene,
    required this.world,
    required this.camera,
    required this.paused,
    required this.tickCount,
    required this.lastPaintMs,
    required this.perf,
    required this.activeTab,
    required this.entityFilter,
    required this.eventLog,
    required this.controls,
    required this.onTabChanged,
    required this.onEntityFilterChanged,
    required this.onTogglePause,
    required this.onReset,
    required this.onClearLog,
    required this.onLog,
  });

  final ShowcaseTier tier;
  final Size viewport;
  final ShowcaseSceneId activeScene;
  final World world;
  final Camera camera;
  final bool paused;
  final int tickCount;
  final double lastPaintMs;
  final ShowcasePerfBuffer perf;
  final int activeTab; // 0=Controls, 1=Entities, 2=JSON
  final String entityFilter;
  final List<String> eventLog;
  final List<Widget> controls;
  final ValueChanged<int> onTabChanged;
  final ValueChanged<String> onEntityFilterChanged;
  final VoidCallback onTogglePause;
  final VoidCallback onReset;
  final VoidCallback onClearLog;
  final ValueChanged<String> onLog;

  @override
  Widget build(BuildContext context) {
    final tabIndex = activeTab.clamp(0, 2);
    return Container(
      color: const Color(0xFF141A24),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
            child: Row(
              children: [
                const Icon(Icons.bug_report, size: 15, color: Color(0xFFC8A66A)),
                const SizedBox(width: 6),
                const Text(
                  'DEBUGGER',
                  style: TextStyle(
                    fontSize: 11,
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
          ),
          // 1. TOP: tabbed settings & inspector (Controls / Entities / JSON)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final (idx, label) in const [
                  (0, 'Controls'),
                  (1, 'Entities'),
                  (2, 'JSON'),
                ])
                  ChoiceChip(
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    label: Text(label, style: const TextStyle(fontSize: 10)),
                    selected: tabIndex == idx,
                    onSelected: (_) => onTabChanged(idx),
                  ),
              ],
            ),
          ),
          const Divider(color: Color(0xFF263248), height: 8),
          Expanded(
            flex: 5,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: switch (tabIndex) {
                0 => ListView(children: controls),
                1 => _buildEntitiesTab(),
                _ => _buildJsonTab(),
              },
            ),
          ),
          const Divider(color: Color(0xFF263248), height: 8),
          // 2. ALWAYS VISIBLE: Perf sparkline profiler
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: _buildPerfSection(),
          ),
          const Divider(color: Color(0xFF263248), height: 8),
          // 3. ALWAYS VISIBLE: Stats under Perf
          Expanded(
            flex: 4,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
              child: _buildStatsSection(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPerfSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            const Text(
              'PERF · PAINT SPARKLINE',
              style: TextStyle(fontSize: 9, color: Colors.white38, letterSpacing: 0.6),
            ),
            const Spacer(),
            InkWell(
              onTap: () {
                perf.clear();
                onLog('Cleared performance buffer');
              },
              child: const Text(
                'Clear',
                style: TextStyle(fontSize: 9, color: Color(0xFF4FC3F7)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Container(
          height: 52,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: const Color(0xFF0B0F16),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: const Color(0xFF263248)),
          ),
          child: CustomPaint(
            painter: _SparklinePainter(perf.samples),
            child: const SizedBox.expand(),
          ),
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _miniStat('cur', '${lastPaintMs.toStringAsFixed(2)}ms'),
            _miniStat('avg', '${perf.avg.toStringAsFixed(2)}ms'),
            _miniStat('p95', '${perf.p95.toStringAsFixed(2)}ms'),
            _miniStat('max', '${perf.max.toStringAsFixed(2)}ms'),
          ],
        ),
      ],
    );
  }

  Widget _miniStat(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 8, color: Colors.white38)),
        Text(value, style: const TextStyle(fontSize: 9, color: Colors.white, fontFamily: 'monospace')),
      ],
    );
  }

  Widget _buildStatsSection() {
    final compRows = <(String, int)>[
      ('Pos', world.componentsOf<Position>().length),
      ('Shape', world.componentsOf<Shape>().length),
      ('Col', world.componentsOf<Collider>().length),
      ('Light', world.componentsOf<Light2D>().length),
      ('Part', world.componentsOf<Particle>().length),
      ('FX', world.componentsOf<ShaderEffect>().length),
    ];
    final maxCount = compRows.fold<int>(1, (a, b) => a > b.$2 ? a : b.$2);

    return ListView(
      children: [
        const Text(
          'STATS',
          style: TextStyle(fontSize: 9, color: Colors.white38, letterSpacing: 0.6),
        ),
        const SizedBox(height: 3),
        _metric('Scene', '${activeScene.title} (${activeScene.packageName})'),
        _metric('Entities', '${world.entities.count} · ticks=$tickCount'),
        _metric(
          'Camera',
          '(${camera.x.toInt()},${camera.y.toInt()}) z=${camera.zoom.toStringAsFixed(2)} r=${(camera.rotation * 180 / 3.141592653589793).toInt()}°',
        ),
        const SizedBox(height: 4),
        for (final (label, count) in compRows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 1.5),
            child: Row(
              children: [
                SizedBox(
                  width: 44,
                  child: Text(label, style: const TextStyle(fontSize: 9, color: Colors.white54)),
                ),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: count / maxCount,
                      minHeight: 5,
                      backgroundColor: const Color(0xFF0E131B),
                      color: const Color(0xFFC8A66A),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                SizedBox(
                  width: 26,
                  child: Text(
                    '$count',
                    textAlign: TextAlign.right,
                    style: const TextStyle(fontSize: 9, color: Colors.white),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                onPressed: onTogglePause,
                icon: Icon(paused ? Icons.play_arrow : Icons.pause, size: 13),
                label: Text(paused ? 'Resume' : 'Pause', style: const TextStyle(fontSize: 10)),
              ),
            ),
            const SizedBox(width: 6),
            OutlinedButton.icon(
              onPressed: onReset,
              icon: const Icon(Icons.refresh, size: 13),
              label: const Text('Reset', style: TextStyle(fontSize: 10)),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildEntitiesTab() {
    final positions = world.componentsOf<Position>();
    final velocities = world.componentsOf<Velocity>();
    final shapes = world.componentsOf<Shape>();
    final colliders = world.componentsOf<Collider>();
    final lights = world.componentsOf<Light2D>();
    final joints = world.componentsOf<Joint>();
    final emitters = world.componentsOf<ParticleEmitter>();
    final names = world.componentsOf<Name>();
    final tags = world.componentsOf<EntityTags>();
    final rows = <String>[];
    final filter = entityFilter.toLowerCase();

    for (var i = 0; i < positions.length; i++) {
      final e = positions.entityAt(i);
      final p = positions.denseAt(i);
      final comps = <String>[
        'Pos(${p.x.toInt()},${p.y.toInt()})',
        if (velocities.get(e) != null) 'Vel',
        if (shapes.get(e) != null) 'Shape',
        if (colliders.get(e) != null) 'Col',
        if (lights.get(e) != null) 'Light',
        if (joints.get(e) != null) 'Joint',
        if (emitters.get(e) != null) 'Emitter',
        if (tags.get(e) != null) 'Tags',
      ];
      final n = names.get(e)?.value;
      final label = n == null ? '#$e ${comps.join(" · ")}' : '#$e $n · ${comps.join(" · ")}';
      if (filter.isEmpty || label.toLowerCase().contains(filter)) {
        rows.add(label);
      }
      if (rows.length >= 120) break;
    }

    return Column(
      children: [
        TextField(
          style: const TextStyle(fontSize: 11, color: Colors.white),
          decoration: const InputDecoration(
            isDense: true,
            hintText: 'Filter entities…',
            prefixIcon: Icon(Icons.filter_list, size: 14),
          ),
          onChanged: onEntityFilterChanged,
        ),
        const SizedBox(height: 4),
        Align(
          alignment: Alignment.centerLeft,
          child: Text(
            'Showing ${rows.length} / ${positions.length} positioned entities',
            style: const TextStyle(fontSize: 9, color: Colors.white38),
          ),
        ),
        const SizedBox(height: 4),
        Expanded(
          child: ListView.builder(
            itemCount: rows.length,
            itemBuilder: (_, i) => Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Text(
                rows[i],
                style: const TextStyle(
                  fontSize: 10,
                  fontFamily: 'monospace',
                  color: Colors.white70,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildJsonTab() {
    final jsonText = const JsonEncoder.withIndent('  ').convert(world.toJson());
    final allLines = jsonText.split('\n');
    const maxLines = 80;
    final preview = allLines.take(maxLines).join('\n');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton.icon(
          onPressed: () {
            Clipboard.setData(ClipboardData(text: jsonText));
            onLog('Copied world JSON snapshot (${jsonText.length} B)');
          },
          icon: const Icon(Icons.copy, size: 13),
          label: Text('Copy JSON (${jsonText.length} B)', style: const TextStyle(fontSize: 10)),
        ),
        if (allLines.length > maxLines)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Previewing first $maxLines of ${allLines.length} lines',
              style: const TextStyle(fontSize: 9, color: Colors.white38),
            ),
          ),
        const SizedBox(height: 6),
        Expanded(
          child: SingleChildScrollView(
            child: SelectableText(
              preview,
              style: const TextStyle(
                fontSize: 10,
                fontFamily: 'monospace',
                color: Color(0xFF90CAF9),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _metric(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1.5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 56,
            child: Text(label, style: const TextStyle(fontSize: 9, color: Colors.white54)),
          ),
          Expanded(
            child: Text(value, style: const TextStyle(fontSize: 9, color: Colors.white)),
          ),
        ],
      ),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  _SparklinePainter(this.samples);
  final List<double> samples;

  @override
  void paint(Canvas canvas, Size size) {
    if (samples.isEmpty) return;
    var maxV = 1.0;
    for (final v in samples) {
      if (v > maxV) maxV = v;
    }
    final line = Paint()
      ..color = const Color(0xFF4FC3F7)
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke;
    final fill = Paint()
      ..color = const Color(0x334FC3F7)
      ..style = PaintingStyle.fill;

    final path = Path();
    final area = Path();
    final dx = samples.length == 1 ? 0.0 : size.width / (samples.length - 1);
    for (var i = 0; i < samples.length; i++) {
      final x = i * dx;
      final y = size.height - (samples[i] / maxV).clamp(0.0, 1.0) * size.height;
      if (i == 0) {
        path.moveTo(x, y);
        area.moveTo(x, size.height);
        area.lineTo(x, y);
      } else {
        path.lineTo(x, y);
        area.lineTo(x, y);
      }
    }
    area.lineTo((samples.length - 1) * dx, size.height);
    area.close();
    canvas.drawPath(area, fill);
    canvas.drawPath(path, line);
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter oldDelegate) => true;
}

/// Docked Events & Log console rendered directly underneath the live preview
/// stage in the center column, with filtering, copy, pause/resume, and clear.
class ShowcaseEventLogDock extends StatelessWidget {
  const ShowcaseEventLogDock({
    super.key,
    required this.entries,
    required this.filter,
    required this.paused,
    required this.onFilterChanged,
    required this.onTogglePause,
    required this.onClear,
    required this.onCopyAll,
    required this.onEmitTestEvent,
  });

  final List<String> entries;
  final String filter;
  final bool paused;
  final ValueChanged<String> onFilterChanged;
  final VoidCallback onTogglePause;
  final VoidCallback onClear;
  final VoidCallback onCopyAll;
  final VoidCallback onEmitTestEvent;

  @override
  Widget build(BuildContext context) {
    final q = filter.trim().toLowerCase();
    final visible = q.isEmpty
        ? entries
        : [for (final e in entries) if (e.toLowerCase().contains(q)) e];

    return Container(
      height: 150,
      color: const Color(0xFF0E131B),
      child: Column(
        children: [
          Container(
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            color: const Color(0xFF141A24),
            child: Row(
              children: [
                const Icon(Icons.terminal, size: 14, color: Color(0xFFC8A66A)),
                const SizedBox(width: 6),
                Text(
                  'EVENTS & LOG (${visible.length}/${entries.length})',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: 150,
                  height: 24,
                  child: TextField(
                    style: const TextStyle(fontSize: 10, color: Colors.white),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: 'Filter log…',
                      hintStyle: const TextStyle(fontSize: 10, color: Colors.white38),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      filled: true,
                      fillColor: const Color(0xFF0B0F16),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(4),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    onChanged: onFilterChanged,
                  ),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: onEmitTestEvent,
                  icon: const Icon(Icons.bolt, size: 13),
                  label: const Text('Ping', style: TextStyle(fontSize: 10)),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                  ),
                ),
                IconButton(
                  tooltip: paused ? 'Resume log' : 'Pause log',
                  iconSize: 15,
                  visualDensity: VisualDensity.compact,
                  icon: Icon(paused ? Icons.play_arrow : Icons.pause),
                  onPressed: onTogglePause,
                ),
                IconButton(
                  tooltip: 'Copy all log entries',
                  iconSize: 14,
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.copy),
                  onPressed: onCopyAll,
                ),
                IconButton(
                  tooltip: 'Clear log',
                  iconSize: 15,
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.delete_outline),
                  onPressed: onClear,
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFF263248)),
          Expanded(
            child: ClipRect(
              child: visible.isEmpty
                  ? const Center(
                      child: Text(
                        'No matching events',
                        style: TextStyle(fontSize: 10, color: Colors.white38),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      itemCount: visible.length,
                      itemBuilder: (_, i) => Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: SelectableText(
                          visible[i],
                          style: const TextStyle(
                            fontSize: 10,
                            fontFamily: 'monospace',
                            color: Color(0xFFB0BEC5),
                          ),
                        ),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
