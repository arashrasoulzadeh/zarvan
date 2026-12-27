import 'dart:async';

import 'gamepad_controller.dart';

/// Pluggable backend for native/platform gamepad rumble motors.
///
/// Register a platform implementation via [GamepadVibrationHaptics.defaultBackend]
/// or pass one directly to [GamepadVibrationHaptics]'s constructor.
abstract interface class GamepadVibrationBackend {
  /// Drives strong and weak motors on controller [index] in `[0.0, 1.0]`.
  Future<void> setVibration(int index, double strong, double weak);
}

/// Implementation of [GamepadHaptics] backed by a pluggable
/// [GamepadVibrationBackend].
///
/// Because `zarvan_flutter` does not hard-depend on a specific platform gamepad
/// plugin, hosts supply a [GamepadVibrationBackend] (either globally via
/// [defaultBackend] or per instance). Without a backend, vibration calls
/// resolve immediately as a safe no-op.
class GamepadVibrationHaptics implements GamepadHaptics {
  /// Optional global vibration backend shared by instances that do not pass
  /// an explicit backend.
  static GamepadVibrationBackend? defaultBackend;

  final int _controllerIndex;
  final GamepadVibrationBackend? _backend;
  bool _isVibrating = false;

  GamepadVibrationHaptics(
    this._controllerIndex, {
    GamepadVibrationBackend? backend,
  }) : _backend = backend;

  factory GamepadVibrationHaptics.internal(
    int index, {
    GamepadVibrationBackend? backend,
  }) = GamepadVibrationHaptics._internal;

  GamepadVibrationHaptics._internal(
    int index, {
    GamepadVibrationBackend? backend,
  }) : _controllerIndex = index,
       _backend = backend;

  /// Controller index targeted by this haptics handle.
  int get controllerIndex => _controllerIndex;

  /// Whether a vibration or pattern is currently active.
  bool get isVibrating => _isVibrating;

  @override
  Future<void> rumble({
    double strongMagnitude = 1.0,
    double weakMagnitude = 1.0,
    Duration duration = const Duration(milliseconds: 200),
  }) async {
    if (_isVibrating) {
      await stop();
    }

    _isVibrating = true;
    try {
      await _setVibration(
        _controllerIndex,
        strongMagnitude.clamp(0.0, 1.0),
        weakMagnitude.clamp(0.0, 1.0),
      );

      await Future.delayed(duration);
      await stop();
    } catch (e) {
      _isVibrating = false;
      rethrow;
    }
  }

  @override
  Future<void> playPattern(HapticPattern pattern) async {
    if (_isVibrating) {
      await stop();
    }

    _isVibrating = true;
    try {
      for (final (duration, intensity) in pattern.steps) {
        if (!_isVibrating) break;

        if (intensity > 0) {
          final clamped = intensity.clamp(0.0, 1.0);
          await _setVibration(_controllerIndex, clamped, clamped);
        } else {
          await _setVibration(_controllerIndex, 0, 0);
        }
        await Future.delayed(duration);
      }
    } finally {
      if (_isVibrating) {
        await stop();
      }
    }
  }

  @override
  Future<void> stop() async {
    if (!_isVibrating) return;
    _isVibrating = false;
    try {
      await _setVibration(_controllerIndex, 0, 0);
    } catch (e) {
      // Ignore errors on stop
    }
  }

  /// Forwards motor intensities to the configured [GamepadVibrationBackend],
  /// or performs an immediate no-op when no backend is installed.
  Future<void> _setVibration(int index, double strong, double weak) async {
    final backend = _backend ?? defaultBackend;
    if (backend == null) return;
    await backend.setVibration(index, strong, weak);
  }
}
