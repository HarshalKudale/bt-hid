import 'dart:math' as math;

/// Turns finger movement (logical pixels per event) into mouse counts.
///
/// speed scales everything; acceleration makes fast swipes travel further while
/// slow movement stays precise.
class PointerCurve {
  const PointerCurve({this.speed = 1.0, this.acceleration = true});

  final double speed;
  final bool acceleration;

  (double, double) apply(double dx, double dy, Duration dt) {
    final base = 1.6 * speed;
    if (!acceleration) return (dx * base, dy * base);
    final ms = math.max(dt.inMicroseconds / 1000.0, 1.0);
    final velocity = math.sqrt(dx * dx + dy * dy) / ms; // px per ms
    // 1x below 0.3 px/ms, up to about 2.6x for fast swipes.
    final gain = 1.0 + (velocity - 0.3).clamp(0.0, 2.0) * 0.8;
    return (dx * base * gain, dy * base * gain);
  }
}
