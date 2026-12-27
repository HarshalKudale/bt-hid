import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../hid/hid.dart';
import '../logic/gestures.dart';
import '../logic/native_touch.dart';
import '../logic/pointer.dart';
import '../settings.dart';
import 'troubleshoot.dart';
import 'widgets/not_connected.dart';

/// True when the connected host has switched our touchpad to multi-touch and the
/// user hasn't asked for the phone-side touchpad.
bool get _nativeMode =>
    Hid.instance.state.multitouch && AppSettings.instance.touchpadMode != 'classic';

/// The system the connected host runs, for shortcut gestures.
String? _hostOs() {
  final s = Hid.instance.state;
  final saved = AppSettings.instance.osFor(s.connected);
  if (saved != null) return saved;
  return guessOs(s.hostByAddress(s.connected))?.name;
}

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
            const TouchpadModeBar(),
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

  // Multi-finger gestures when the phone does the touchpad work.
  Offset? _groupStart; // centroid when the current finger count began
  int _groupCount = 0;
  bool _swipeFired = false;
  double? _pinchStart;
  bool _pinching = false;
  int _pinchSteps = 0;
  String? _flash;
  Timer? _flashTimer;

  // Native mode: the host is the touchpad driver; fingers go straight through.
  bool _native = false;

  AppSettings get _s => AppSettings.instance;

  @override
  void dispose() {
    _flashTimer?.cancel();
    NativeTouch.instance.reset();
    super.dispose();
  }

  void _haptic() {
    if (_s.haptics) HapticFeedback.selectionClick();
  }

  Future<void> _click(int mask) async {
    _haptic();
    _hid.mouseButtons(mask);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    _hid.mouseButtons(0);
  }

  Offset get _centroid {
    var sum = Offset.zero;
    for (final p in _pointers.values) {
      sum += p;
    }
    return sum / _pointers.length.toDouble();
  }

  double get _spread {
    final ps = _pointers.values.toList();
    return ps.length < 2 ? 0 : (ps[0] - ps[1]).distance;
  }

  void _regroup() {
    _groupCount = _pointers.length;
    _groupStart = _pointers.isEmpty ? null : _centroid;
    _pinchStart = _pointers.length == 2 ? _spread : null;
    _pinchSteps = 0;
  }

  void _show(String label) {
    _flashTimer?.cancel();
    setState(() => _flash = label);
    _flashTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _flash = null);
    });
  }

  void _run(GestureAction a) {
    _haptic();
    switch (a) {
      case KeyCombo(:final modifiers, :final usage):
        _hid.tap(usage, modifiers);
      case ConsumerKey(:final usage):
        _hid.consumerTap(usage);
    }
    _show(a.label);
  }

  void _onDown(PointerDownEvent e) {
    if (_pointers.isEmpty) _native = _nativeMode;
    if (_native) {
      _pointers[e.pointer] = e.localPosition;
      NativeTouch.instance.down(e.pointer, e.localPosition);
      setState(() => _active = true);
      return;
    }
    if (_pointers.isEmpty) {
      _gestureStart = DateTime.now();
      _lastMove = _gestureStart;
      _moved = false;
      _maxFingers = 0;
      _swipeFired = false;
      _pinching = false;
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
    _regroup();
    setState(() => _active = true);
  }

  void _onMove(PointerMoveEvent e) {
    final prev = _pointers[e.pointer];
    if (prev == null) return;
    _pointers[e.pointer] = e.localPosition;
    if (_native) {
      NativeTouch.instance.move(e.pointer, e.localPosition);
      return;
    }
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
      final spread = _spread;
      final start = _pinchStart ?? spread;
      final travel = (_centroid - (_groupStart ?? _centroid)).distance;
      final change = spread - start;
      if (!_pinching && change.abs() > 36 && change.abs() > travel * 1.2) {
        _pinching = true;
      }
      if (_pinching) {
        // One zoom step per 60 px of spread change.
        final steps = (change / 60).truncate();
        while (_pinchSteps < steps) {
          _pinchSteps++;
          _run(pinchAction(_hostOs(), zoomIn: true));
        }
        while (_pinchSteps > steps) {
          _pinchSteps--;
          _run(pinchAction(_hostOs(), zoomIn: false));
        }
        return;
      }
      // Each finger reports its own move; halve so two fingers count once.
      final sign = _s.naturalScroll ? 1.0 : -1.0;
      _hid.scroll(
        sign * delta.dy / _scrollStep / 2,
        -sign * delta.dx / _scrollStep / 2,
      );
    } else if (_pointers.length >= 3 && !_swipeFired && _groupStart != null) {
      final d = _centroid - _groupStart!;
      final dir = swipeDirection(d.dx, d.dy, threshold: 70);
      if (dir != null) {
        _swipeFired = true;
        final os = _hostOs();
        final action = os == null ? null : swipeAction(os, _groupCount, dir);
        if (action != null) {
          _run(action);
        } else {
          _show(os == null ? 'Pick the system above for gestures' : 'No shortcut for this swipe');
        }
      }
    }
  }

  void _onUp(PointerEvent e) {
    _pointers.remove(e.pointer);
    _downPos.remove(e.pointer);
    if (_native) {
      NativeTouch.instance.up(e.pointer);
      if (_pointers.isEmpty) setState(() => _active = false);
      return;
    }
    if (_pointers.isNotEmpty) {
      _regroup();
      return;
    }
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
    if (_swipeFired || _pinching) return;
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
    final native = _nativeMode;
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
        child: Stack(
          alignment: Alignment.center,
          children: [
            AnimatedOpacity(
              duration: const Duration(milliseconds: 200),
              opacity: _active || _flash != null ? 0 : 1,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(native ? Icons.gesture : Icons.touch_app_outlined, size: 40, color: scheme.outline),
                  const SizedBox(height: 8),
                  Text(
                    native
                        ? 'Works like a laptop touchpad.\nThe device handles taps, scrolling\nand 3 or 4 finger gestures.'
                        : 'Move with one finger · tap to click\nTwo fingers to scroll, pinch to zoom\n3 or 4 fingers to swipe · tap, then hold to drag',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.outline),
                  ),
                ],
              ),
            ),
            if (_flash != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: scheme.inverseSurface.withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  _flash!,
                  style: TextStyle(color: scheme.onInverseSurface, fontWeight: FontWeight.w600),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Shows how gestures work for the connected device and lets the user pick its
/// system (for shortcut gestures) or switch between touchpad modes.
class TouchpadModeBar extends StatelessWidget {
  const TouchpadModeBar({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([Hid.instance, s]),
      builder: (context, _) {
        final st = Hid.instance.state;
        if (!st.isConnected) return const SizedBox.shrink();
        final scheme = Theme.of(context).colorScheme;
        final t = Theme.of(context).textTheme;
        final hostName = st.connectedName ?? 'this device';
        if (st.connectedNeedsRepair) {
          return Card(
            color: scheme.tertiaryContainer,
            margin: const EdgeInsets.only(bottom: 10),
            child: ListTile(
              leading: Icon(Icons.auto_awesome, color: scheme.onTertiaryContainer),
              title: Text('Pair again for trackpad gestures',
                  style: t.titleSmall?.copyWith(color: scheme.onTertiaryContainer)),
              subtitle: Text(
                'This update added real touchpad support. Remove the phone on $hostName, then pair again from Devices → Add device.',
                style: t.bodySmall?.copyWith(color: scheme.onTertiaryContainer),
              ),
              onTap: () => TroubleshootSheet.show(context, host: st.hostByAddress(st.connected)),
            ),
          );
        }
        final native = _nativeMode;
        final os = _hostOs();
        final osLabel = os == null ? 'Choose system' : HostOs.values.byName(os).label;
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(children: [
            Expanded(
              child: native
                  ? Row(children: [
                      Icon(Icons.gesture, size: 18, color: scheme.primary),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text('Real touchpad: $hostName handles gestures',
                            style: t.labelLarge, overflow: TextOverflow.ellipsis),
                      ),
                    ])
                  : Align(
                      alignment: Alignment.centerLeft,
                      child: ActionChip(
                        avatar: Icon(os == null ? Icons.help_outline : HostOs.values.byName(os).icon, size: 18),
                        label: Text('Gestures for $osLabel'),
                        onPressed: () => _pickOs(context, st.connected!),
                      ),
                    ),
            ),
            if (st.multitouch || s.touchpadMode == 'classic')
              PopupMenuButton<String>(
                tooltip: 'Touchpad mode',
                icon: const Icon(Icons.more_vert),
                initialValue: s.touchpadMode,
                onSelected: (v) => s.update((x) => x.touchpadMode = v),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'auto', child: Text('Real touchpad when the device supports it')),
                  PopupMenuItem(value: 'classic', child: Text('Phone touchpad with shortcut gestures')),
                ],
              ),
          ]),
        );
      },
    );
  }

  void _pickOs(BuildContext context, String address) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const ListTile(
            title: Text('What does this device run?'),
            subtitle: Text('3 and 4 finger swipes and pinch send that system\'s shortcuts.'),
          ),
          for (final os in HostOs.values)
            ListTile(
              leading: Icon(os.icon),
              title: Text(os.label),
              onTap: () {
                AppSettings.instance.setOsFor(address, os.name);
                Navigator.pop(context);
              },
            ),
        ]),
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
