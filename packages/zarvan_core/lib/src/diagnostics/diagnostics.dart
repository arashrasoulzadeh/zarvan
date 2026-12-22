/// Lightweight frame telemetry for development and physical-device checks.
class PerformanceDiagnostics {
  int frames = 0;
  double elapsed = 0;
  double totalFrameTime = 0;
  double worstFrameTime = 0;

  double get averageFrameTimeMs =>
      frames == 0 ? 0 : totalFrameTime * 1000 / frames;

  double get averageFps =>
      averageFrameTimeMs == 0 ? 0 : 1000 / averageFrameTimeMs;

  void record(double dt) {
    if (dt.isNaN || dt.isInfinite || dt < 0) return;
    frames++;
    elapsed += dt;
    totalFrameTime += dt;
    if (dt > worstFrameTime) worstFrameTime = dt;
  }

  void reset() {
    frames = 0;
    elapsed = 0;
    totalFrameTime = 0;
    worstFrameTime = 0;
  }

  Map<String, Object> get snapshot => {
    'frames': frames,
    'elapsedSeconds': elapsed,
    'averageFps': averageFps,
    'averageFrameTimeMs': averageFrameTimeMs,
    'worstFrameTimeMs': worstFrameTime * 1000,
  };
}

/// Development-only audio lifecycle counters. These never affect playback.
class AudioDiagnostics {
  AudioDiagnostics({required this.sfxAssets});

  final Set<String> sfxAssets;
  int preloadRequests = 0;
  int warmupRequests = 0;
  int focusPauses = 0;
  int focusResumes = 0;
  int playbackRequests = 0;
  int playbackErrors = 0;
  String? lastSound;

  bool get hasAssets => sfxAssets.isNotEmpty;

  Map<String, Object?> get snapshot => {
    'sfxAssets': sfxAssets.length,
    'preloadRequests': preloadRequests,
    'warmupRequests': warmupRequests,
    'focusPauses': focusPauses,
    'focusResumes': focusResumes,
    'playbackRequests': playbackRequests,
    'playbackErrors': playbackErrors,
    'lastSound': lastSound,
  };
}
