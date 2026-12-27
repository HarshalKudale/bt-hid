import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../hid/hid.dart';
import '../logic/pointer.dart';
import '../settings.dart';
import 'widgets/not_connected.dart';

/// Laptop-style touchpad.
///
/// One finger moves, tap clicks, two-finger tap right-clicks, three-finger tap
/// middle-clicks, two fingers scroll, tap then hold to drag.
class TouchpadPage extends StatelessWidget {
  const TouchpadPage({super.key});

  @override
  Widget build(BuildContext context) {
    return NotConnectedGate(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
        child: Column(
          children: [
            const Expanded(child: TouchSurface()),
            const SizedBox(height: 10),
            const AirMouseButton(),
            SizedBox(
              height: 64,
              child: Row(
                children: const [
                  Expanded(
                    flex: 3,
                    child: _ClickButton(mask: 1, label: 'Left'),
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: _ClickButton(mask: 4, label: 'Middle'),
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    flex: 3,
                    child: _ClickButton(mask: 2, label: 'Right'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class TouchSurface extends StatefulWidget {
  const TouchSurface({super.key});

  @override
  State<TouchSurface> createState() => _TouchSurfaceState();
}

class _TouchSurfaceState extends State<TouchSurface> {
  static const _tapMaxMs = 200;
  static const _tapSlop = 10.0;
  static const _dragWindowMs = 260;
  static const _scrollStep = 14.0; // logical px per wheel notch

  final _hid = Hid.instance;
  final _pointers = <int, Offset>{};
  final _downPos = <int, Offset>{};
  int _maxFingers = 0;
  DateTime _gestureStart = DateTime.now();
  DateTime _lastMove = DateTime.now();
  DateTime _lastTapUp = DateTime.fromMillisecondsSinceEpoch(0);
  bool _moved = false;
  bool _dragging = false;
  bool _active = false;

  AppSettings get _s => AppSettings.instance;

  void _haptic() {
    if (_s.haptics) HapticFeedback.selectionClick();
  }

  Future<void> _click(int mask) async {
    _haptic();
    _hid.mouseButtons(mask);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    _hid.mouseButtons(0);
  }

  void _onDown(PointerDownEvent e) {
    if (_pointers.isEmpty) {
      _gestureStart = DateTime.now();
      _lastMove = _gestureStart;
      _moved = false;
      _maxFingers = 0;
      final sinceTap = _gestureStart.difference(_lastTapUp).inMilliseconds;
      if (_s.tapToClick && sinceTap < _dragWindowMs) {
        _dragging = true;
        _hid.mouseButtons(1);
        _haptic();
      }
    }
    _pointers[e.pointer] = e.localPosition;
    _downPos[e.pointer] = e.localPosition;
    if (_pointers.length > _maxFingers) _maxFingers = _pointers.length;
    setState(() => _active = true);
  }

  void _onMove(PointerMoveEvent e) {
    final prev = _pointers[e.pointer];
    if (prev == null) return;
    _pointers[e.pointer] = e.localPosition;
    final start = _downPos[e.pointer]!;
    if ((e.localPosition - start).distance > _tapSlop) _moved = true;

    final now = DateTime.now();
    final dt = now.difference(_lastMove);
    final delta = e.localPosition - prev;

    if (_pointers.length == 1) {
      _lastMove = now;
      final curve = PointerCurve(
        speed: _s.pointerSpeed,
        acceleration: _s.acceleration,
      );
      final (dx, dy) = curve.apply(delta.dx, delta.dy, dt);
      _hid.mouseMove(dx, dy);
    } else if (_pointers.length == 2) {
      // Each finger reports its own move; halve so two fingers count once.
      final sign = _s.naturalScroll ? 1.0 : -1.0;
      _hid.scroll(
        sign * delta.dy / _scrollStep / 2,
        -sign * delta.dx / _scrollStep / 2,
      );
    }
  }

  void _onUp(PointerEvent e) {
    _pointers.remove(e.pointer);
    _downPos.remove(e.pointer);
    if (_pointers.isNotEmpty) return;
    setState(() => _active = false);

    final now = DateTime.now();
    final quick = now.difference(_gestureStart).inMilliseconds < _tapMaxMs;
    if (_dragging) {
      _dragging = false;
      _hid.mouseButtons(0);
      _lastTapUp = DateTime.fromMillisecondsSinceEpoch(0);
      // A quick second tap without movement is a double-click.
      if (quick && !_moved) _click(1);
      return;
    }
    if (_s.tapToClick && quick && !_moved) {
      switch (_maxFingers) {
        case 1:
          _click(1);
          _lastTapUp = now;
        case 2:
          _click(2);
        default:
          _click(4);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _onDown,
      onPointerMove: _onMove,
      onPointerUp: _onUp,
      onPointerCancel: _onUp,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        decoration: BoxDecoration(
          color: _active
              ? scheme.surfaceContainerHighest
              : scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(
            color: _active
                ? scheme.primary.withValues(alpha: 0.6)
                : scheme.outlineVariant,
          ),
        ),
        child: Center(
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 200),
            opacity: _active ? 0 : 1,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.touch_app_outlined, size: 40, color: scheme.outline),
                const SizedBox(height: 8),
                Text(
                  'Move with one finger · tap to click\nTwo fingers to scroll or right-click\nTap, then hold to drag',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: scheme.outline),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Press-and-hold mouse button.
class _ClickButton extends StatefulWidget {
  const _ClickButton({required this.mask, required this.label});

  final int mask;
  final String label;

  @override
  State<_ClickButton> createState() => _ClickButtonState();
}

class _ClickButtonState extends State<_ClickButton> {
  bool _down = false;

  void _set(bool down) {
    if (_down == down) return;
    setState(() => _down = down);
    if (down && AppSettings.instance.haptics) HapticFeedback.lightImpact();
    Hid.instance.mouseButtons(down ? widget.mask : 0);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 90),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: _down ? scheme.primary : scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          widget.label,
          style: TextStyle(
            color: _down ? scheme.onPrimary : scheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

/// Hold to move the cursor by turning the phone (gyroscope air mouse).
class AirMouseButton extends StatefulWidget {
  const AirMouseButton({super.key});

  @override
  State<AirMouseButton> createState() => _AirMouseButtonState();
}

class _AirMouseButtonState extends State<AirMouseButton> {
  bool _on = false;
  int _fingers = 0;

  void _set(int delta) {
    _fingers = (_fingers + delta).clamp(0, 5);
    final on = _fingers > 0;
    if (on == _on) return;
    setState(() => _on = on);
    final s = AppSettings.instance;
    if (on && s.haptics) HapticFeedback.mediumImpact();
    Hid.instance.gyro(on, sensitivity: s.gyroSpeed * s.pointerSpeed);
  }

  @override
  void dispose() {
    if (_on) Hid.instance.gyro(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: Hid.instance,
      builder: (context, _) {
        if (!Hid.instance.state.gyroAvailable) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Listener(
            onPointerDown: (_) => _set(1),
            onPointerUp: (_) => _set(-1),
            onPointerCancel: (_) => _set(-1),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              height: 52,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(26),
                gradient: _on
                    ? LinearGradient(colors: [scheme.primary, scheme.tertiary])
                    : null,
                color: _on ? null : scheme.secondaryContainer,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.screen_rotation_alt,
                    color: _on ? scheme.onPrimary : scheme.onSecondaryContainer,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    _on
                        ? 'Turn the phone to move the pointer'
                        : 'Hold for air mouse',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: _on
                          ? scheme.onPrimary
                          : scheme.onSecondaryContainer,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
