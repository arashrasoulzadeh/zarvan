import 'package:flutter/services.dart';

import 'gamepad_controller.dart';
import 'input.dart';

/// A snapshot of keyboard and gamepad bindings for one input mode.
/// Empty maps disable that kind of physical binding in this context.
class InputActionContext {
  /// Copies the supplied bindings so later changes to the caller's maps
  /// cannot accidentally affect an inactive context.
  InputActionContext({
    Map<LogicalKeyboardKey, String> keyboard = const {},
    Map<int, String> buttons = const {},
    Map<int, (String, String)> axes = const {},
    Map<int, String> axisNames = const {},
  }) : keyboard = Map.unmodifiable(keyboard),
       buttons = Map.unmodifiable(buttons),
       axes = Map.unmodifiable(axes),
       axisNames = Map.unmodifiable(axisNames);

  /// Captures the current live bindings, including player remaps.
  factory InputActionContext.capture(
    InputController input, {
    GamepadController? gamepad,
  }) => InputActionContext(
    keyboard: input.bindings,
    buttons: gamepad?.buttonBindings ?? const {},
    axes: gamepad?.axisBindings ?? const {},
    axisNames: gamepad?.axisNames ?? const {},
  );

  /// Logical keyboard key bindings.
  final Map<LogicalKeyboardKey, String> keyboard;

  /// Gamepad button bindings.
  final Map<int, String> buttons;

  /// Positive and negative actions for each gamepad axis.
  final Map<int, (String, String)> axes;

  /// Continuous logical names for gamepad axes.
  final Map<int, String> axisNames;
}

/// Switches named input modes without replacing the live input state or
/// controllers. Intended for games that keep the same controller across
/// gameplay, menus and dialogue.
///
/// The existing binding maps must be mutable, as required by the remapping
/// APIs. Use one context manager per set of controllers.
class InputActionContexts {
  /// Captures the controllers' current bindings as the initial context.
  InputActionContexts({
    required this.input,
    this.gamepad,
    String initialId = 'gameplay',
  }) : _activeId = initialId {
    _validateId(initialId);
    if (gamepad != null && !identical(gamepad!.input, input)) {
      throw ArgumentError('The gamepad must use the same InputController.');
    }
    _contexts[initialId] = InputActionContext.capture(input, gamepad: gamepad);
  }

  /// Keyboard controller and shared logical state used by every context.
  final InputController input;

  /// Optional gamepad sharing the keyboard controller's logical state.
  final GamepadController? gamepad;

  final _contexts = <String, InputActionContext>{};
  String _activeId;

  /// Identifier of the currently active mode.
  String get activeId => _activeId;

  /// Registered context IDs, in registration order.
  List<String> get ids => List.unmodifiable(_contexts.keys);

  /// Registers a new mode. Existing IDs cannot be replaced accidentally.
  void register(String id, InputActionContext context) {
    _validateId(id);
    if (_contexts.containsKey(id)) {
      throw ArgumentError.value(id, 'id', 'Context already registered.');
    }
    _contexts[id] = context;
  }

  /// Returns a snapshot of a mode, including any live remaps if it is active.
  InputActionContext contextFor(String id) {
    final context = _contexts[id];
    if (context == null) {
      throw ArgumentError.value(id, 'id', 'Unknown input context.');
    }
    return id == _activeId
        ? InputActionContext.capture(input, gamepad: gamepad)
        : context;
  }

  /// Saves the outgoing mode's remaps and activates another mode.
  /// Clears pressed actions, axes and pending remap captures so stale state
  /// cannot carry over. Subsequent physical events use the new bindings.
  /// Activating the already active mode is a no-op.
  void activate(String id) {
    final next = contextFor(id);
    if (id == _activeId) return;

    _contexts[_activeId] = InputActionContext.capture(input, gamepad: gamepad);
    input.bindings
      ..clear()
      ..addAll(next.keyboard);
    final pad = gamepad;
    if (pad != null) {
      pad.buttonBindings
        ..clear()
        ..addAll(next.buttons);
      pad.axisBindings
        ..clear()
        ..addAll(next.axes);
      pad.axisNames
        ..clear()
        ..addAll(next.axisNames);
      pad.captureNextButtonDown = null;
    }
    input.captureNextKeyDown = null;
    input.state.pressedActions.clear();
    input.state.axisValues.clear();
    _activeId = id;
  }

  static void _validateId(String id) {
    if (id.isEmpty || id.trim() != id) {
      throw ArgumentError.value(id, 'id', 'Use a non-empty, trimmed ID.');
    }
  }
}
