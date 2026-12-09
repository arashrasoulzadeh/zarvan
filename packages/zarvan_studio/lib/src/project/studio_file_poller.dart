import 'dart:async';

import 'package:flutter/widgets.dart';

/// Polls for external file changes less often while the Studio window is
/// inactive, checking immediately on resume before returning to normal polling.
/// Autosaves and explicit file operations are independent of this timer.
class StudioFilePoller with WidgetsBindingObserver {
  final Duration _interval;
  final VoidCallback _check;
  Timer? _timer;
  late bool _active;

  /// Inactive windows poll at one fifth of the foreground frequency.
  StudioFilePoller(this._interval, this._check) {
    final binding = WidgetsBinding.instance;
    final state = binding.lifecycleState;
    _active = state == null || state == AppLifecycleState.resumed;
    binding.addObserver(this);
    _schedule();
  }

  void _schedule() {
    _timer?.cancel();
    _timer = Timer.periodic(_active ? _interval : _interval * 5, (_) {
      _check();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final active = state == AppLifecycleState.resumed;
    if (_active == active) return;
    _active = active;
    _schedule();
    if (active) _check();
  }

  /// Releases the timer and lifecycle observer when its editor closes.
  void dispose() {
    _timer?.cancel();
    _timer = null;
    WidgetsBinding.instance.removeObserver(this);
  }
}
