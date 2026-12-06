import 'package:zarvan_core/zarvan_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart' show FrameStats;

import '../prefs/strings.dart';

/// How long a preview painter takes, smoothed so the number is readable. Kept for
/// custom preview renderers; the runtime preview reports [FrameStats.paintMs].
class PaintTimer {
  /// The most recent paint, in milliseconds.
  double lastMs = 0;

  /// An exponential moving average of recent paints (new samples weigh 20%).
  double averageMs = 0;

  /// How many paints were recorded.
  int frames = 0;

  /// Records one paint of [ms] milliseconds.
  void record(double ms) {
    lastMs = ms;
    averageMs = frames == 0 ? ms : averageMs * 0.8 + ms * 0.2;
    frames++;
  }
}

/// Live timings from the running preview's [WorldProfiler]: the step cost, the entity count,
/// a sparkline of recent step times, and the slowest systems with their smoothed and worst
/// times. Runtime preview rendering also reports the engine's measured paint cost.
///
/// The step and system numbers are the *simulation* cost. In runtime preview mode, the paint line comes
/// from the same EngineView painter used by games.
class ProfilerPanel extends StatelessWidget {
  const ProfilerPanel({
    super.key,
    required this.profiler,
    this.paintTimer,
    this.frameStats,
    this.rows = 6,
  });

  final WorldProfiler profiler;

  /// When given, the studio's own paint cost is shown too (the numbers below it are simulation only).
  final PaintTimer? paintTimer;

  /// Timings from the engine renderer used by the runtime preview.
  final FrameStats? frameStats;

  /// How many systems to list, slowest first.
  final int rows;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final systems = profiler.report().take(rows).toList();
    final style = theme.textTheme.bodySmall?.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Material(
      key: const Key('profiler-panel'),
      color: theme.colorScheme.surface.withValues(alpha: 0.88),
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: SizedBox(
          width: 230,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                StudioStrings.t('preview_view.profiler.step', {
                  'ms': profiler.stepMs.toStringAsFixed(2),
                  'entities': profiler.entityCount,
                }),
                key: const Key('profiler-summary'),
                style: theme.textTheme.labelMedium,
              ),
              if (frameStats != null && frameStats!.paintMs > 0)
                Text(
                  StudioStrings.t('preview_view.profiler.enginePaint', {
                    'ms': frameStats!.paintMs.toStringAsFixed(2),
                  }),
                  key: const Key('profiler-paint'),
                  style: theme.textTheme.labelMedium,
                )
              else if (paintTimer != null && paintTimer!.frames > 0)
                Text(
                  StudioStrings.t('preview_view.profiler.paint', {
                    'ms': paintTimer!.lastMs.toStringAsFixed(2),
                    'average': paintTimer!.averageMs.toStringAsFixed(2),
                  }),
                  key: const Key('profiler-paint'),
                  style: theme.textTheme.labelMedium,
                ),
              const SizedBox(height: 4),
              SizedBox(
                height: 28,
                width: double.infinity,
                child: CustomPaint(
                  key: const Key('profiler-sparkline'),
                  painter: _Sparkline([
                    for (final v in profiler.stepHistory.toList()) v,
                  ], theme.colorScheme.primary),
                ),
              ),
              const SizedBox(height: 4),
              if (systems.isEmpty)
                Text(
                  StudioStrings.t('preview_view.profiler.empty'),
                  key: const Key('profiler-empty'),
                  style: style,
                )
              else
                for (final t in systems)
                  Row(
                    key: Key('profiler-row-${t.name}'),
                    children: [
                      Expanded(
                        child: Text(
                          t.name,
                          style: style,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        StudioStrings.t('preview_view.profiler.average', {
                          'ms': t.averageMs.toStringAsFixed(3),
                        }),
                        style: style,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        StudioStrings.t('preview_view.profiler.max', {
                          'ms': t.maxMs.toStringAsFixed(2),
                        }),
                        style: style,
                      ),
                    ],
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Sparkline extends CustomPainter {
  _Sparkline(this.values, this.color);

  final List<double> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final top = values.reduce((a, b) => a > b ? a : b);
    final scale = top <= 0 ? 0.0 : size.height / top;
    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final x = size.width * i / (values.length - 1);
      final y = size.height - values[i] * scale;
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(_Sparkline old) => true;
}
