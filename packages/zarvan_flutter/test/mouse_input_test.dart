import 'package:flutter/gestures.dart'
    show kPrimaryMouseButton, kSecondaryMouseButton;
import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart';

void main() {
  test('InputController unifies mouse button and wheel bindings with InputState', () {
    final controller = InputController();
    final input = Input(controller.state);

    controller.bindMouseButton(kPrimaryMouseButton, 'fire');
    controller.bindMouseButton(kSecondaryMouseButton, 'aim');
    controller.bindWheel(MouseWheelDirection.up, 'next_weapon');
    controller.bindWheel(MouseWheelDirection.down, 'prev_weapon');

    controller.handlePointerDown(kPrimaryMouseButton);
    input.update();
    expect(input.justPressed('fire'), isTrue);
    expect(input.isDown('aim'), isFalse);

    controller.handlePointerUp(kPrimaryMouseButton);
    input.update();
    expect(input.justReleased('fire'), isTrue);

    controller.handlePointerScroll(dy: -120);
    input.update();
    expect(input.justPressed('next_weapon'), isTrue);
    expect(controller.state.axis('scrollY'), -120);

    controller.clearWheelPulse();
    input.update();
    expect(input.isDown('next_weapon'), isFalse);
    expect(controller.state.axis('scrollY'), 0.0);
  });
}
