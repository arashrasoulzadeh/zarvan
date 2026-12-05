import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show KeyEventResult;

/// Rendering-facing input contract. The app shell owns key bindings and
/// controller state; rendering only forwards events and displays diagnostics.
abstract interface class RenderingInputSource {
  KeyEventResult handleKeyEvent(KeyEvent event);

  Set<String> get pressedActions;

  String labelFor(String action);
}
