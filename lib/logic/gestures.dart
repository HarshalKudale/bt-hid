import 'dart:math' as math;

/// Swipe directions for multi-finger gestures.
enum SwipeDir { up, down, left, right }

/// What a gesture sends: a keyboard shortcut or a media/app key.
sealed class GestureAction {
  const GestureAction(this.label);
  final String label;
}

class KeyCombo extends GestureAction {
  const KeyCombo(super.label, this.modifiers, this.usage);
  final int modifiers;
  final int usage;
}

class ConsumerKey extends GestureAction {
  const ConsumerKey(super.label, this.usage);
  final int usage;
}

// Usage codes kept local so this file stays free of Flutter imports (unit tests).
const _ctrl = 0x01, _shift = 0x02, _alt = 0x04, _gui = 0x08;
const _tab = 0x2B, _d = 0x07, _n = 0x11, _h = 0x0B, _space = 0x2C, _equal = 0x2E, _minus = 0x2D;
const _right = 0x4F, _left = 0x50, _down = 0x51, _up = 0x52, _pageUp = 0x4B, _pageDown = 0x4E;
const _leftGui = 0xE3;
const _acHome = 0x0223, _acBack = 0x0224;

/// Shortcut that stands in for a 3- or 4-finger swipe on hosts that don't take
/// real multi-touch. [os] is a HostOs name (windows, mac, linux, androidTv,
/// android, ipad, chromeos).
GestureAction? swipeAction(String os, int fingers, SwipeDir dir) {
  final four = fingers >= 4;
  switch (os) {
    case 'windows':
      return switch (dir) {
        SwipeDir.up => const KeyCombo('Task view', _gui, _tab),
        SwipeDir.down => const KeyCombo('Show desktop', _gui, _d),
        SwipeDir.left => four
            ? const KeyCombo('Next desktop', _ctrl | _gui, _right)
            : const KeyCombo('Previous app', _alt | _shift, _tab),
        SwipeDir.right => four
            ? const KeyCombo('Previous desktop', _ctrl | _gui, _left)
            : const KeyCombo('Switch app', _alt, _tab),
      };
    case 'mac':
      return switch (dir) {
        SwipeDir.up => const KeyCombo('Mission Control', _ctrl, _up),
        SwipeDir.down => const KeyCombo('App windows', _ctrl, _down),
        SwipeDir.left => const KeyCombo('Next space', _ctrl, _right),
        SwipeDir.right => const KeyCombo('Previous space', _ctrl, _left),
      };
    case 'linux':
      return switch (dir) {
        SwipeDir.up => const KeyCombo('Overview', 0, _leftGui),
        SwipeDir.down => const KeyCombo('Overview', 0, _leftGui),
        SwipeDir.left => const KeyCombo('Next workspace', _gui, _pageDown),
        SwipeDir.right => const KeyCombo('Previous workspace', _gui, _pageUp),
      };
    case 'android':
    case 'androidTv':
      return switch (dir) {
        SwipeDir.up => const ConsumerKey('Home', _acHome),
        SwipeDir.down => const KeyCombo('Notifications', _gui, _n),
        SwipeDir.left => const ConsumerKey('Back', _acBack),
        SwipeDir.right => const KeyCombo('Recent apps', _alt, _tab),
      };
    case 'ipad':
      return switch (dir) {
        SwipeDir.up => const KeyCombo('Home', _gui, _h),
        SwipeDir.down => const KeyCombo('Search', _gui, _space),
        SwipeDir.left || SwipeDir.right => const KeyCombo('Switch app', _gui, _tab),
      };
    case 'chromeos':
      return switch (dir) {
        SwipeDir.left => const KeyCombo('Previous app', _alt | _shift, _tab),
        SwipeDir.right => const KeyCombo('Switch app', _alt, _tab),
        _ => null,
      };
  }
  return null;
}

/// Zoom shortcut for a pinch: Cmd on Apple hosts, Ctrl elsewhere.
KeyCombo pinchAction(String? os, {required bool zoomIn}) {
  final mod = (os == 'mac' || os == 'ipad') ? _gui : _ctrl;
  return zoomIn ? KeyCombo('Zoom in', mod, _equal) : KeyCombo('Zoom out', mod, _minus);
}

/// Direction of a swipe from its total movement, or null below [threshold].
SwipeDir? swipeDirection(double dx, double dy, {double threshold = 60}) {
  if (math.max(dx.abs(), dy.abs()) < threshold) return null;
  if (dx.abs() > dy.abs()) return dx < 0 ? SwipeDir.left : SwipeDir.right;
  return dy < 0 ? SwipeDir.up : SwipeDir.down;
}

/// Converts a position on the phone (logical pixels) to touchpad units:
/// 1 logical pixel is about 1/160 inch, and the touchpad reports 30 units per mm.
int toTouchUnits(double logicalPx) {
  const unitsPerMm = 30.0;
  const mmPerPx = 25.4 / 160;
  return (logicalPx * mmPerPx * unitsPerMm).round().clamp(0, 3000);
}
