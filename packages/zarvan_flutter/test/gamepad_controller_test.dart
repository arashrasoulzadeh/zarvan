import 'package:shared_preferences/shared_preferences.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeVibrationBackend implements GamepadVibrationBackend {
  final List<(int index, double strong, double weak)> calls = [];

  @override
  Future<void> setVibration(int index, double strong, double weak) async {
    calls.add((index, strong, weak));
  }
}

void main() {
  test(
    'handleButtonDown/Up sets the bound action, ignores an unbound button id',
    () {
      final controller = GamepadController(input: InputController());

      controller.handleButtonDown(0); // bound to 'jump' by default
      expect(controller.input.state.isPressed('jump'), isTrue);

      controller.handleButtonUp(0);
      expect(controller.input.state.isPressed('jump'), isFalse);

      controller.handleButtonDown(999); // unbound
      expect(controller.input.state.pressedActions, isEmpty);
    },
  );

  test(
    'handleAxis reports the raw value under axisNames regardless of bindings',
    () {
      final controller = GamepadController(input: InputController());
      controller.handleAxis(0, 0.75);
      expect(controller.input.state.axis('moveX'), 0.75);
    },
  );

  test(
    'handleAxis past the positive deadzone presses the positive action, not the negative',
    () {
      final controller = GamepadController(input: InputController());
      controller.handleAxis(0, 0.9);
      expect(controller.input.state.isPressed('right'), isTrue);
      expect(controller.input.state.isPressed('left'), isFalse);
    },
  );

  test(
    'handleAxis past the negative deadzone presses the negative action, not the positive',
    () {
      final controller = GamepadController(input: InputController());
      controller.handleAxis(0, -0.9);
      expect(controller.input.state.isPressed('left'), isTrue);
      expect(controller.input.state.isPressed('right'), isFalse);
    },
  );

  test('handleAxis inside the deadzone presses neither direction', () {
    final controller = GamepadController(input: InputController());
    controller.handleAxis(0, 0.05);
    expect(controller.input.state.isPressed('right'), isFalse);
    expect(controller.input.state.isPressed('left'), isFalse);
  });

  test(
    'a stick recentered after being pushed clears the previously-pressed direction',
    () {
      final controller = GamepadController(input: InputController());
      controller.handleAxis(0, 0.9);
      expect(controller.input.state.isPressed('right'), isTrue);

      controller.handleAxis(0, 0.0);
      expect(controller.input.state.isPressed('right'), isFalse);
    },
  );

  test('a custom deadzone is respected', () {
    final controller = GamepadController(
      input: InputController(),
      defaultDeadzone: 0.5,
    );
    controller.handleAxis(0, 0.3);
    expect(
      controller.input.state.isPressed('right'),
      isFalse,
      reason: '0.3 is inside the wider 0.5 deadzone',
    );

    controller.handleAxis(0, 0.6);
    expect(controller.input.state.isPressed('right'), isTrue);
  });

  test('custom bindings override the defaults entirely', () {
    final controller = GamepadController(
      input: InputController(),
      buttonBindings: {5: 'dash'},
      axisBindings: {},
      axisNames: {},
    );

    controller.handleButtonDown(0); // default binding no longer applies
    expect(controller.input.state.pressedActions, isEmpty);

    controller.handleButtonDown(5);
    expect(controller.input.state.isPressed('dash'), isTrue);
  });

  test(
    'button/axis input and keyboard/touch input share the same InputState',
    () {
      final input = InputController();
      final gamepad = GamepadController(input: input);

      input.setAction('jump', true); // e.g. from touch
      gamepad.handleButtonDown(12); // d-pad up, bound to 'up'

      expect(input.state.isPressed('jump'), isTrue);
      expect(input.state.isPressed('up'), isTrue);
    },
  );

  test(
    'GamepadManager connects controllers to its own InputController',
    () {
      final input = InputController();
      final manager = GamepadManager(input: input);

      manager.onGamepadConnected(
        index: 0,
        gamepad: const <String, Object>{},
        buttonCount: 16,
        axisCount: 4,
      );

      final controller = manager.getController(0);
      expect(controller, isNotNull);
      expect(controller!.input, same(input));

      manager.handleButtonDown(0, 0);
      expect(input.state.isPressed('jump'), isTrue);
      manager.handleButtonUp(0, 0);
      expect(input.state.isPressed('jump'), isFalse);
    },
  );

  test(
    'GamepadRemapManager.startGamepadRebind binds the captured button and clears capture',
    () {
      final input = InputController();
      final manager = GamepadManager(input: input);
      manager.onGamepadConnected(
        index: 0,
        gamepad: const <String, Object>{},
        buttonCount: 16,
        axisCount: 4,
      );
      final remap = GamepadRemapManager(
        inputController: input,
        gamepadManager: manager,
      );

      remap.startGamepadRebind('jump', 0);
      final controller = manager.getController(0)!;
      expect(controller.captureNextButtonDown, isNotNull);

      manager.handleButtonDown(0, 7);
      expect(controller.captureNextButtonDown, isNull);
      expect(controller.buttonBindings[7], 'jump');
      expect(controller.buttonBindings.containsKey(0), isFalse);
    },
  );

  test(
    'GamepadRemapManager saves and restores button, axis, name and deadzone bindings',
    () async {
      SharedPreferences.setMockInitialValues({});
      final input = InputController();
      final manager = GamepadManager(input: input);
      manager.onGamepadConnected(
        index: 1,
        gamepad: const <String, Object>{},
        buttonCount: 16,
        axisCount: 4,
      );
      final controller = manager.getController(1)!;
      controller.buttonBindings[7] = 'dash';
      controller.axisBindings[2] = ('aimRight', 'aimLeft');
      controller.axisNames[2] = 'aimX';
      controller.setDeadzone(2, 0.35);

      final remap = GamepadRemapManager(
        inputController: input,
        gamepadManager: manager,
      );
      await remap.saveGamepadBindings(1);

      // Mutate and reload to verify persistence.
      controller.buttonBindings.clear();
      controller.axisBindings.clear();
      controller.axisNames.clear();
      controller.axisDeadzones.clear();

      final loaded = await remap.loadGamepadBindings(1);
      expect(loaded, isTrue);
      expect(controller.buttonBindings[7], 'dash');
      expect(controller.axisBindings[2], ('aimRight', 'aimLeft'));
      expect(controller.axisNames[2], 'aimX');
      expect(controller.getDeadzone(2), 0.35);
      expect(await remap.loadGamepadBindings(3), isFalse);
    },
  );

  test(
    'GamepadVibrationHaptics forwards controller index to pluggable backend',
    () async {
      final backend = _FakeVibrationBackend();
      final haptics = GamepadVibrationHaptics(2, backend: backend);

      await haptics.rumble(
        strongMagnitude: 0.8,
        weakMagnitude: 0.4,
        duration: Duration.zero,
      );
      expect(backend.calls, equals([(2, 0.8, 0.4), (2, 0.0, 0.0)]));

      backend.calls.clear();
      await haptics.playPattern(
        HapticPattern([(Duration.zero, 0.6), (Duration.zero, 0.0)]),
      );
      expect(
        backend.calls,
        equals([(2, 0.6, 0.6), (2, 0.0, 0.0), (2, 0.0, 0.0)]),
      );
    },
  );
}
