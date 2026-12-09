import 'dart:async';
import 'dart:isolate';

import 'package:path/path.dart' as p;

import 'asset_index.dart';

Future<AssetIndex> _scan(String root) => Isolate.run(() => AssetIndex.scan(root));

/// Shares overlapping project asset scans across editors in one Studio engine.
/// Completed results are not retained, so later requests see disk changes.
class ProjectAssetScans {
  final Future<AssetIndex> Function(String) _scanner;
  final _pending = <String, Future<AssetIndex>>{};

  /// An injectable scanner makes coalescing and failures testable.
  ProjectAssetScans({Future<AssetIndex> Function(String)? scanner})
    : _scanner = scanner ?? _scan;

  /// Joins an in-flight scan unless the caller explicitly requests a fresh one.
  Future<AssetIndex> scan(String root, {bool fresh = false}) {
    final key = p.normalize(p.absolute(root));
    final existing = _pending[key];
    if (!fresh && existing != null) return existing;
    late final Future<AssetIndex> pending;
    pending = Future<AssetIndex>.sync(() => _scanner(key)).whenComplete(() {
      if (identical(_pending[key], pending)) _pending.remove(key);
    });
    _pending[key] = pending;
    return pending;
  }
}

/// One scan coordinator per Flutter engine, shared by the project and levels.
final projectAssetScans = ProjectAssetScans();
