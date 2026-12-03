import 'dart:convert';

import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import 'studio_project.dart';

/// Coordinates the standalone Studio's Home and project windows.
///
/// Each project gets its own Flutter engine and keeps the Home window alive so
/// the project toolbar can bring Home forward without closing the workspace.
class StudioDesktopWindows {
  StudioDesktopWindows._();

  static const MethodChannel _linuxWindowFocus = MethodChannel(
    'com.zarvan.studio/window_focus',
  );

  static WindowController? _current;
  static String? _homeWindowId;
  static String? _initialProjectRoot;

  static String? get initialProjectRoot => _initialProjectRoot;

  static bool get _isDesktop =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.linux);

  /// Initializes this engine from its native multi-window arguments.
  ///
  /// If the multi-window plugin is unavailable, Studio keeps its in-window
  /// navigation fallback.
  static Future<void> initialize() async {
    if (!_isDesktop) return;
    try {
      final current = await WindowController.fromCurrentEngine();
      _current = current;
      final arguments = _decodeArguments(current.arguments);
      if (arguments?['type'] == 'project' && arguments?['root'] is String) {
        _initialProjectRoot = p.normalize(
          p.absolute(arguments!['root'] as String),
        );
        _homeWindowId = arguments['homeWindowId'] as String?;
      } else {
        _homeWindowId = current.windowId;
        if (defaultTargetPlatform == TargetPlatform.linux) {
          try {
            await current.setWindowMethodHandler((call) async {
              if (call.method == 'focus') {
                await _linuxWindowFocus.invokeMethod<void>('focus');
              }
            });
          } on Object {
            // Keep opening projects available if the runner lacks the focus bridge.
          }
        }
      }
    } on Object {
      _current = null;
      _initialProjectRoot = null;
      _homeWindowId = null;
    }
  }

  /// Opens [project] in a separate native window when the standalone runner is
  /// initialized. Returns false for embedded apps or when native windows fail.
  static Future<bool> openProject(StudioProject project) async {
    if (_current == null || _initialProjectRoot != null || !_isDesktop) {
      return false;
    }
    final root = p.normalize(p.absolute(project.root));
    try {
      for (final window in await WindowController.getAll()) {
        final arguments = _decodeArguments(window.arguments);
        if (arguments?['type'] == 'project' &&
            arguments?['root'] is String &&
            p.normalize(p.absolute(arguments!['root'] as String)) == root) {
          await window.show();
          return true;
        }
      }

      final homeWindowId = _homeWindowId;
      if (homeWindowId == null) return false;
      final window = await WindowController.create(
        WindowConfiguration(
          hiddenAtLaunch: true,
          arguments: jsonEncode({
            'type': 'project',
            'root': root,
            'homeWindowId': homeWindowId,
          }),
        ),
      );
      await window.show();
      return true;
    } on Object {
      return false;
    }
  }

  /// Brings the still-open Home window forward without closing the project.
  static Future<void> focusHome() async {
    final homeWindowId = _homeWindowId;
    if (homeWindowId == null || !_isDesktop) return;
    try {
      if (defaultTargetPlatform == TargetPlatform.linux) {
        try {
          await WindowController.fromWindowId(
            homeWindowId,
          ).invokeMethod<void>('focus');
          return;
        } on Object {
          // Fall through to show if the native focus bridge is unavailable.
        }
      }
      await WindowController.fromWindowId(homeWindowId).show();
    } on Object {
      // The Home window may already have closed; keep the project usable.
    }
  }

  static Map<String, dynamic>? _decodeArguments(String arguments) {
    if (arguments.isEmpty) return null;
    try {
      final decoded = jsonDecode(arguments);
      return decoded is Map<String, dynamic> ? decoded : null;
    } on FormatException {
      return null;
    }
  }
}
