import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';

/// Tracks concurrent work that may need a user-visible loading overlay.
class LoadingController extends ChangeNotifier {
  LoadingController({
    this.showAfter = const Duration(milliseconds: 100),
    bool enabled = true,
  }) : _enabled = enabled;

  /// Delay before the overlay appears. Short tasks stay invisible.
  final Duration showAfter;
  final LinkedHashMap<int, _LoadingState> _tasks = LinkedHashMap();
  Timer? _showTimer;
  int _nextId = 0;
  bool _visible = false;
  bool _disposed = false;
  bool _enabled;

  bool get isVisible => _visible;
  bool get enabled => _enabled;

  set enabled(bool value) {
    if (_enabled == value || _disposed) return;
    _enabled = value;
    _showTimer?.cancel();
    _showTimer = null;
    if (!_enabled) {
      _visible = false;
    } else if (_tasks.isNotEmpty) {
      _scheduleShow();
    }
    notifyListeners();
  }

  int get activeCount => _tasks.length;
  String? get label => _tasks.values.isEmpty ? null : _tasks.values.last.label;
  double? get progress =>
      _tasks.values.isEmpty ? null : _tasks.values.last.progress;

  /// Active work in insertion order, for custom loading screens and SDKs.
  List<LoadingTaskSnapshot> get tasks => List.unmodifiable(
    _tasks.entries.map(
      (entry) => LoadingTaskSnapshot(
        id: entry.key,
        label: entry.value.label,
        progress: entry.value.progress,
      ),
    ),
  );

  /// Starts a task and returns a handle for progress updates and completion.
  LoadingTask begin(String label) {
    if (_disposed) throw StateError('LoadingController is disposed.');
    final id = _nextId++;
    _tasks[id] = _LoadingState(label);
    if (_tasks.length == 1) _scheduleShow();
    notifyListeners();
    return LoadingTask._(this, id);
  }

  /// Tracks a future and releases its task on success or error.
  Future<T> track<T>(String label, Future<T> Function() work) async {
    final task = begin(label);
    try {
      return await work();
    } finally {
      task.finish();
    }
  }

  void _report(int id, {String? label, double? progress}) {
    final state = _tasks[id];
    if (state == null) return;
    if (label != null) state.label = label;
    if (progress != null) state.progress = progress.clamp(0, 1).toDouble();
    notifyListeners();
  }

  void _scheduleShow() {
    if (!_enabled || _tasks.isEmpty || _visible || _showTimer != null) return;
    _showTimer = Timer(showAfter, () {
      _showTimer = null;
      if (_tasks.isNotEmpty && _enabled && !_disposed) {
        _visible = true;
        notifyListeners();
      }
    });
  }

  void _finish(int id) {
    if (_tasks.remove(id) == null) return;
    if (_tasks.isEmpty) {
      _showTimer?.cancel();
      _showTimer = null;
      _visible = false;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _showTimer?.cancel();
    _showTimer = null;
    _tasks.clear();
    super.dispose();
  }
}

/// Read-only view of one active operation tracked by [LoadingController].
class LoadingTaskSnapshot {
  const LoadingTaskSnapshot({
    required this.id,
    required this.label,
    required this.progress,
  });

  /// Unique only for the lifetime of this [LoadingController].
  final int id;
  final String label;

  /// Null until the operation reports determinate progress.
  final double? progress;
}

/// A single loading operation managed by [LoadingController].
class LoadingTask {
  LoadingTask._(this._controller, this._id);

  final LoadingController _controller;
  final int _id;
  bool _finished = false;

  void report({String? label, double? progress}) {
    if (!_finished) _controller._report(_id, label: label, progress: progress);
  }

  void finish() {
    if (_finished) return;
    _finished = true;
    _controller._finish(_id);
  }
}

class _LoadingState {
  _LoadingState(this.label);
  String label;
  double? progress;
}
