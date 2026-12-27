import 'package:bthid/logic/gestures.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('swipe direction needs enough travel and picks the main axis', () {
    expect(swipeDirection(30, 10), isNull);
    expect(swipeDirection(-90, 20), SwipeDir.left);
    expect(swipeDirection(10, -100), SwipeDir.up);
  });

  test('windows swipes map to task view and app or desktop switching', () {
    final up = swipeAction('windows', 3, SwipeDir.up) as KeyCombo;
    expect((up.modifiers, up.usage), (0x08, 0x2B)); // Win+Tab
    final three = swipeAction('windows', 3, SwipeDir.right) as KeyCombo;
    expect((three.modifiers, three.usage), (0x04, 0x2B)); // Alt+Tab
    final four = swipeAction('windows', 4, SwipeDir.left) as KeyCombo;
    expect((four.modifiers, four.usage), (0x01 | 0x08, 0x4F)); // Ctrl+Win+Right
  });

  test('mac swipes use Control with arrows', () {
    final up = swipeAction('mac', 3, SwipeDir.up) as KeyCombo;
    expect((up.modifiers, up.usage), (0x01, 0x52));
  });

  test('android swipes use home and back keys', () {
    expect(swipeAction('android', 3, SwipeDir.up), isA<ConsumerKey>());
    expect((swipeAction('androidTv', 3, SwipeDir.left) as ConsumerKey).usage, 0x0224);
  });

  test('pinch uses Cmd on Apple hosts and Ctrl elsewhere', () {
    expect(pinchAction('mac', zoomIn: true).modifiers, 0x08);
    expect(pinchAction('windows', zoomIn: false).modifiers, 0x01);
    expect(pinchAction(null, zoomIn: true).usage, 0x2E);
  });

  test('touch units clamp to the touchpad range', () {
    expect(toTouchUnits(0), 0);
    expect(toTouchUnits(160), 762); // one inch is 25.4 mm at 30 units per mm
    expect(toTouchUnits(10000), 3000);
  });
}
