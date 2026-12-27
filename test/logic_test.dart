import 'package:bthid/logic/gamepad_state.dart';
import 'package:bthid/logic/pointer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('GamepadState', () {
    test('neutral pack', () {
      expect(GamepadState().pack(), [0, 8, 0, 0, 0, 0, 0, 0]);
    });

    test('hat directions go clockwise from up', () {
      final g = GamepadState()..up = true;
      expect(g.hat, 0);
      g.right = true;
      expect(g.hat, 1);
      g.up = false;
      expect(g.hat, 2);
      g
        ..right = false
        ..down = true
        ..left = true;
      expect(g.hat, 5);
    });

    test('axes and triggers scale and clamp', () {
      final g = GamepadState()
        ..lx = 1
        ..ly = -2
        ..rt = 1
        ..lt = 0.2;
      final p = g.pack();
      expect(p[2], 127);
      expect(p[3], -127);
      expect(p[7], 255);
      expect(p[6], 51);
      // Right trigger past halfway also presses digital button 10 (bit 9).
      expect(p[0] & (1 << 9), isNot(0));
      expect(p[0] & (1 << 8), 0);
    });

    test('buttons set and clear', () {
      final g = GamepadState()..setButton(3, true);
      expect(g.buttons, 8);
      g.setButton(3, false);
      expect(g.buttons, 0);
    });
  });

  test('dead zone zeroes small input and rescales the rest', () {
    expect(applyDeadZone(0.05, 0.0, 0.1), (0.0, 0.0));
    final (x, y) = applyDeadZone(1.0, 0.0, 0.1);
    expect(x, closeTo(1.0, 1e-9));
    expect(y, 0.0);
    final (hx, _) = applyDeadZone(0.55, 0.0, 0.1);
    expect(hx, closeTo(0.5, 1e-9));
  });

  test('pointer acceleration only boosts fast movement', () {
    const c = PointerCurve(speed: 1, acceleration: true);
    final (slow, _) = c.apply(1, 0, const Duration(milliseconds: 16));
    final (fast, _) = c.apply(40, 0, const Duration(milliseconds: 16));
    expect(slow, closeTo(1.6, 1e-9));
    expect(fast / 40, greaterThan(slow));
  });
}
