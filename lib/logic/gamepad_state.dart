import 'dart:math' as math;

/// Gamepad state as the phone's controls see it, packed for the HID report.
class GamepadState {
  int buttons = 0;
  bool up = false, down = false, left = false, right = false;
  double lx = 0, ly = 0, rx = 0, ry = 0; // -1..1, y down is positive
  double lt = 0, rt = 0; // 0..1

  void setButton(int bit, bool pressed) {
    buttons = pressed ? (buttons | (1 << bit)) : (buttons & ~(1 << bit));
  }

  /// Hat switch: 0 = up, then clockwise in 45 degree steps; 8 = centred.
  int get hat {
    final v = (up ? -1 : 0) + (down ? 1 : 0);
    final h = (left ? -1 : 0) + (right ? 1 : 0);
    if (v == 0 && h == 0) return 8;
    const table = {
      (-1, 0): 0, (-1, 1): 1, (0, 1): 2, (1, 1): 3,
      (1, 0): 4, (1, -1): 5, (0, -1): 6, (-1, -1): 7,
    };
    return table[(v, h)]!;
  }

  static int axis(double v) => (v.clamp(-1.0, 1.0) * 127).round();
  static int trigger(double v) => (v.clamp(0.0, 1.0) * 255).round();

  /// [buttons, hat, lx, ly, rx, ry, lt, rt] for the native side.
  List<int> pack() {
    var b = buttons;
    // Analog triggers also press the digital trigger buttons past halfway.
    if (lt > 0.5) b |= 1 << 8;
    if (rt > 0.5) b |= 1 << 9;
    return [b, hat, axis(lx), axis(ly), axis(rx), axis(ry), trigger(lt), trigger(rt)];
  }

  void reset() {
    buttons = 0;
    up = down = left = right = false;
    lx = ly = rx = ry = lt = rt = 0;
  }
}

/// Applies a radial dead zone and rescales the rest to the full range.
(double, double) applyDeadZone(double x, double y, double deadZone) {
  final m = math.sqrt(x * x + y * y);
  if (m <= deadZone) return (0, 0);
  final scaled = ((m - deadZone) / (1 - deadZone)).clamp(0.0, 1.0);
  return (x / m * scaled, y / m * scaled);
}
