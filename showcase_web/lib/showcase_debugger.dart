import 'dart:convert';

import 'package:flutter/material.dart' hide Action, Velocity;
import 'package:flutter/services.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart' hide Text;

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

/// Advanced 6-tab Live Debugger & Performance Profiler panel shared across
/// all 26 showcase scenes (Desktop docked, Tablet collapsible, Mobile sheet).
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
  final int activeTab;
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
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final (idx, label) in const [
                  (0, 'Stats'),
                  (1, 'Perf'),
                  (2, 'Controls'),
                  (3, 'Entities'),
                  (4, 'JSON'),
                  (5, 'Log'),
                ])
                  ChoiceChip(
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    label: Text(label, style: const TextStyle(fontSize: 10)),
                    selected: activeTab == idx,
                    onSelected: (_) => onTabChanged(idx),
                  ),
              ],
            ),
          ),
          const Divider(color: Color(0xFF263248), height: 10),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: switch (activeTab) {
                0 => _buildStatsTab(),
                1 => _buildPerfTab(),
                2 => ListView(children: controls),
                3 => _buildEntitiesTab(),
                4 => _buildJsonTab(),
                _ => _buildLogTab(),
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatsTab() {
    final compRows = <(String, int)>[
      ('Position', world.componentsOf<Position>().length),
      ('Shape', world.componentsOf<Shape>().length),
      ('Collider', world.componentsOf<Collider>().length),
      ('Light2D', world.componentsOf<Light2D>().length),
      ('Particle', world.componentsOf<Particle>().length),
      ('ShaderEffect', world.componentsOf<ShaderEffect>().length),
    ];
    final maxCount = compRows.fold<int>(1, (a, b) => a > b.$2 ? a : b.$2);

    return ListView(
      children: [
        _metric('Scene', activeScene.title),
        _metric('Category', activeScene.category.label),
        _metric('Package', activeScene.packageName),
        _metric('Entities', '${world.entities.count}'),
        _metric('Ticks', '$tickCount'),
        _metric('Paint ms', lastPaintMs.toStringAsFixed(2)),
        _metric(
          'Camera',
          '(${camera.x.toInt()},${camera.y.toInt()}) z=${camera.zoom.toStringAsFixed(2)} r=${(camera.rotation * 180 / 3.141592653589793).toInt()}°',
        ),
        const SizedBox(height: 8),
        const Text(
          'COMPONENT BREAKDOWN',
          style: TextStyle(fontSize: 9, color: Colors.white38, letterSpacing: 0.6),
        ),
        const SizedBox(height: 4),
        for (final (label, count) in compRows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                SizedBox(
                  width: 78,
                  child: Text(label, style: const TextStyle(fontSize: 10, color: Colors.white54)),
                ),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: count / maxCount,
                      minHeight: 6,
                      backgroundColor: const Color(0xFF0E131B),
                      color: const Color(0xFFC8A66A),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                SizedBox(
                  width: 28,
                  child: Text(
                    '$count',
                    textAlign: TextAlign.right,
                    style: const TextStyle(fontSize: 10, color: Colors.white),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                onPressed: onTogglePause,
                icon: Icon(paused ? Icons.play_arrow : Icons.pause, size: 14),
                label: Text(paused ? 'Resume' : 'Pause', style: const TextStyle(fontSize: 11)),
              ),
            ),
            const SizedBox(width: 6),
            OutlinedButton.icon(
              onPressed: onReset,
              icon: const Icon(Icons.refresh, size: 14),
              label: const Text('Reset', style: TextStyle(fontSize: 11)),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildPerfTab() {
    return ListView(
      children: [
        const Text(
          'PAINT TIME SPARKLINE (ms)',
          style: TextStyle(fontSize: 9, color: Colors.white38, letterSpacing: 0.6),
        ),
        const SizedBox(height: 6),
        Container(
          height: 92,
          padding: const EdgeInsets.all(6),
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
        const SizedBox(height: 8),
        _metric('Current', '${lastPaintMs.toStringAsFixed(2)} ms'),
        _metric('Average', '${perf.avg.toStringAsFixed(2)} ms'),
        _metric('p95', '${perf.p95.toStringAsFixed(2)} ms'),
        _metric('Peak', '${perf.max.toStringAsFixed(2)} ms'),
        _metric('Samples', '${perf.samples.length} / ${perf.capacity}'),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () {
            perf.clear();
            onLog('Cleared performance buffer');
          },
          icon: const Icon(Icons.cleaning_services, size: 13),
          label: const Text('Clear Samples', style: TextStyle(fontSize: 10)),
        ),
      ],
    );
  }

  Widget _buildEntitiesTab() {
    final positions = world.componentsOf<Position>();
    final shapes = world.componentsOf<Shape>();
    final colliders = world.componentsOf<Collider>();
    final names = world.componentsOf<Name>();
    final tags = world.componentsOf<EntityTags>();
    final rows = <String>[];
    final filter = entityFilter.toLowerCase();

    for (var i = 0; i < positions.length; i++) {
      final e = positions.entityAt(i);
      final p = positions.denseAt(i);
      final comps = <String>[
        'Pos(${p.x.toInt()},${p.y.toInt()})',
        if (shapes.get(e) != null) 'Shape',
        if (colliders.get(e) != null) 'Col',
        if (tags.get(e) != null) 'Tags',
      ];
      final n = names.get(e)?.value;
      final label = n == null ? '#$e ${comps.join(" · ")}' : '#$e $n · ${comps.join(" · ")}';
      if (filter.isEmpty || label.toLowerCase().contains(filter)) {
        rows.add(label);
      }
      if (rows.length >= 100) break;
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
        const SizedBox(height: 6),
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
    final preview = jsonText.split('\n').take(48).join('\n');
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

  Widget _buildLogTab() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton.icon(
          onPressed: onClearLog,
          icon: const Icon(Icons.delete_outline, size: 13),
          label: Text('Clear Log (${eventLog.length})', style: const TextStyle(fontSize: 10)),
        ),
        const SizedBox(height: 6),
        Expanded(
          child: ListView.builder(
            itemCount: eventLog.length,
            itemBuilder: (_, i) => Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Text(
                eventLog[i],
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

  Widget _metric(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 78,
            child: Text(label, style: const TextStyle(fontSize: 10, color: Colors.white54)),
          ),
          Expanded(
            child: Text(value, style: const TextStyle(fontSize: 10, color: Colors.white)),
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
