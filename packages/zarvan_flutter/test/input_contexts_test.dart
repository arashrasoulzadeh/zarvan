import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart';

void main() {
  test('switches keyboard and gamepad contexts without replacing live state', () {
    final input = InputController();
    final pad = GamepadController(input: input);
    final state = input.state;
    final bindings = input.bindings;
    final contexts = InputActionContexts(input: input, gamepad: pad);
    contexts.register('menu', InputActionContext(
      keyboard: {LogicalKeyboardKey.space: 'confirm'},
      buttons: {0: 'confirm'},
      axes: {0: ('next', 'previous')},
      axisNames: {0: 'menuX'},
    ));
    const down = KeyDownEvent(
      physicalKey: PhysicalKeyboardKey.space,
      logicalKey: LogicalKeyboardKey.space,
      timeStamp: Duration.zero,
    );
    input.handleKeyEvent(down);
    pad.handleAxis(0, 0.8);
    expect(state.pressedActions, containsAll(['jump', 'right']));
    expect(state.axis('moveX'), 0.8);
    input.captureNextKeyDown = (_) => fail('stale keyboard capture');
    pad.captureNextButtonDown = (_) => fail('stale gamepad capture');

    contexts.activate('menu');
    expect(contexts.activeId, 'menu');
    expect(identical(input.state, state), isTrue);
    expect(identical(input.bindings, bindings), isTrue);
    expect(state.pressedActions, isEmpty);
    expect(state.axisValues, isEmpty);
    expect(input.captureNextKeyDown, isNull);
    expect(pad.captureNextButtonDown, isNull);
    input.handleKeyEvent(down);
    pad.handleButtonDown(0);
    pad.handleAxis(0, -0.8);
    expect(state.pressedActions, {'confirm', 'previous'});
    expect(state.axis('menuX'), -0.8);
    expect(state.axis('moveX'), 0);

    contexts.activate('gameplay');
    expect(state.pressedActions, isEmpty);
    expect(state.axisValues, isEmpty);
    expect(input.bindings, InputController.defaultBindings());
    expect(pad.buttonBindings, GamepadController.defaultButtonBindings());
    expect(pad.axisBindings, GamepadController.defaultAxisBindings());
    expect(pad.axisNames, GamepadController.defaultAxisNames());
  });

  test('preserves active remaps independently for each named mode', () {
    final input = InputController();
    final pad = GamepadController(input: input);
    final contexts = InputActionContexts(input: input, gamepad: pad);
    final source = {LogicalKeyboardKey.enter: 'advance'};
    contexts.register('dialogue', InputActionContext(keyboard: source));
    source.clear();
    input.bind(LogicalKeyboardKey.keyJ, 'jump');
    pad.buttonBindings[4] = 'jump';

    contexts.activate('dialogue');
    expect(input.bindings, {LogicalKeyboardKey.enter: 'advance'});
    expect(pad.buttonBindings, isEmpty);
    input.bind(LogicalKeyboardKey.space, 'advance');
    pad.buttonBindings[0] = 'advance';

    contexts.activate('gameplay');
    expect(input.bindings[LogicalKeyboardKey.keyJ], 'jump');
    expect(pad.buttonBindings[4], 'jump');
    expect(input.bindings[LogicalKeyboardKey.enter], isNull);
    contexts.activate('dialogue');
    expect(input.bindings[LogicalKeyboardKey.space], 'advance');
    expect(pad.buttonBindings, {0: 'advance'});
    expect(contexts.contextFor('gameplay').buttons[4], 'jump');
    expect(() => contexts.contextFor('dialogue').keyboard.clear(),
        throwsUnsupportedError);
  });

  test('unknown and duplicate modes do not change active bindings or state', () {
    final input = InputController();
    final contexts = InputActionContexts(input: input);
    input.setAction('jump', true);
    expect(() => contexts.activate('missing'), throwsArgumentError);
    expect(() => contexts.register('gameplay', InputActionContext()),
        throwsArgumentError);
    expect(() => contexts.register(' ', InputActionContext()), throwsArgumentError);
    contexts.activate('gameplay');
    expect(contexts.activeId, 'gameplay');
    expect(input.state.isPressed('jump'), isTrue);
    expect(contexts.ids, ['gameplay']);
    expect(() => InputActionContexts(
      input: input,
      gamepad: GamepadController(input: InputController()),
    ), throwsArgumentError);
  });
}
