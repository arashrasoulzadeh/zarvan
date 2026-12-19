import 'dart:ui' as ui;

// Keep the legacy SDK import for Flutter versions before 3.47.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../logic/loading_controller.dart';

/// Full-screen dimmed and blurred loading treatment for slow engine work.
class LoadingOverlay extends StatelessWidget {
  const LoadingOverlay({super.key, required this.controller});

  final LoadingController controller;

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 8, sigmaY: 8),
        child: ColoredBox(
          color: const Color(0xB8000000),
          child: Center(
            child: AnimatedBuilder(
              animation: controller,
              builder: (context, _) {
                final progress = controller.progress;
                final tasks = controller.tasks;
                final textStyle = Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(color: Colors.white);
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (tasks.length <= 1) ...[
                      if (progress == null)
                        const SizedBox.square(
                          dimension: 30,
                          child: CircularProgressIndicator(strokeWidth: 3),
                        )
                      else
                        SizedBox(
                          width: 180,
                          child: LinearProgressIndicator(value: progress),
                        ),
                      const SizedBox(height: 14),
                      Text(
                        controller.label ?? 'Loading...',
                        textAlign: TextAlign.center,
                        style: textStyle,
                      ),
                    ] else ...[
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 300),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Loading ${tasks.length} tasks',
                              textAlign: TextAlign.center,
                              style: textStyle,
                            ),
                            const SizedBox(height: 14),
                            for (final task in tasks.take(3)) ...[
                              Text(
                                task.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(color: Colors.white),
                              ),
                              const SizedBox(height: 5),
                              LinearProgressIndicator(
                                value: task.progress,
                                minHeight: 4,
                              ),
                              const SizedBox(height: 10),
                            ],
                            if (tasks.length > 3)
                              Text(
                                '+ ${tasks.length - 3} more',
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: Colors.white70),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
