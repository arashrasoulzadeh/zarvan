import 'dart:ui' as ui;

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
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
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
                      style: Theme.of(
                        context,
                      ).textTheme.titleMedium?.copyWith(color: Colors.white),
                    ),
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
