import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart' show FrameStats;

/// Summarizes measured frame durations in milliseconds.
Map<String, double> frameSummary(Iterable<double> samples) {
  final sorted = samples.toList()..sort();
  if (sorted.isEmpty) return {};
  double percentile(double p) => sorted[((sorted.length - 1) * p).round()];
  return {
    'mean': sorted.reduce((a, b) => a + b) / sorted.length,
    'p95': percentile(.95),
    'p99': percentile(.99),
    'max': sorted.last,
  };
}

/// Captures Flutter frame timings and engine metrics while the panel is open.
class PerformanceCapture extends StatefulWidget {
  const PerformanceCapture({
    super.key,
    required this.world,
    required this.frames,
  });
  final World world;
  final FrameStats frames;

  @override
  State<PerformanceCapture> createState() => _PerformanceCaptureState();
}

class _PerformanceCaptureState extends State<PerformanceCapture> {
  final samples = <Map<String, double>>[];
  Timer? timer;
  bool recording = true;
  String? error;

  void onTimings(List<FrameTiming> timings) {
    if (!recording) return;
    for (final timing in timings) {
      samples.add({
        'frameMs': timing.totalSpan.inMicroseconds / 1000,
        'buildMs': timing.buildDuration.inMicroseconds / 1000,
        'rasterMs': timing.rasterDuration.inMicroseconds / 1000,
      });
    }
    if (samples.length > 600) samples.removeRange(0, samples.length - 600);
  }

  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addTimingsCallback(onTimings);
    timer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (mounted && recording) setState(() {});
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    SchedulerBinding.instance.removeTimingsCallback(onTimings);
    super.dispose();
  }

  Map<String, Object?> snapshot() => {
    'samples': samples.length,
    for (final key in ['frameMs', 'buildMs', 'rasterMs'])
      key: frameSummary(samples.map((sample) => sample[key]!)),
    'processRssBytes': ProcessInfo.currentRss,
    'engine': widget.world.profiler?.toJson(),
    'renderer': widget.frames.toJson(),
  };

  Future<void> export() async {
    try {
      final target = await getSaveLocation(
        suggestedName: 'studio-profile.json',
      );
      if (target == null) return;
      await File(target.path).writeAsString(
        const JsonEncoder.withIndent('  ')
            .convert({'summary': snapshot(), 'frames': samples}),
      );
    } on Object catch (e) {
      if (mounted) setState(() => error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final report = snapshot();
    return AlertDialog(
      title: const Text('Preview performance capture'),
      content: SizedBox(
        width: 650,
        height: 420,
        child: ListView(
          children: [
            const Text(
              'Build and raster timings cover Flutter frames. Raster time is not GPU utilization.',
            ),
            for (final key in ['frameMs', 'buildMs', 'rasterMs'])
              Text('$key: ${report[key]}'),
            Text('Process RSS: ${report['processRssBytes']} bytes'),
            Text('Engine step: ${widget.world.profiler?.stepPercentiles()}'),
            Text(
              'Paint: ${widget.frames.paintMs.toStringAsFixed(2)} ms · Lighting: ${widget.frames.lightingMs.toStringAsFixed(2)} ms',
            ),
            for (final system
                in widget.world.profiler?.report() ?? <SystemTiming>[])
              ListTile(
                dense: true,
                title: Text(system.name),
                subtitle: Text(
                  'Average ${system.averageMs.toStringAsFixed(3)} ms · Max ${system.maxMs.toStringAsFixed(3)} ms',
                ),
              ),
            if (error != null) Text(error!),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => setState(() => recording = !recording),
          child: Text(recording ? 'Pause capture' : 'Resume capture'),
        ),
        TextButton(
          onPressed: () => setState(samples.clear),
          child: const Text('Clear'),
        ),
        TextButton(onPressed: export, child: const Text('Export')),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }
}
