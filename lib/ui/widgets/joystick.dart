import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Analog stick. Reports x and y in -1..1 (y down is positive) while a finger
/// is on it, and (0, 0) when released. A quick tap without moving counts as a
/// stick click (L3/R3).
class Joystick extends StatefulWidget {
  const Joystick({super.key, required this.size, required this.onChanged, this.onPressChanged});

  final double size;
  final void Function(double x, double y) onChanged;
  final ValueChanged<bool>? onPressChanged;

  @override
  State<Joystick> createState() => _JoystickState();
}

class _JoystickState extends State<Joystick> {
  Offset _knob = Offset.zero; // -1..1
  int? _pointer;
  DateTime _downAt = DateTime.now();
  bool _moved = false;

  void _update(Offset local) {
    final r = widget.size / 2;
    var v = (local - Offset(r, r)) / r;
    final m = v.distance;
    if (m > 1) v = v / m;
    if (v.distance > 0.15) _moved = true;
    setState(() => _knob = v);
    widget.onChanged(v.dx, v.dy);
  }

  Future<void> _release() async {
    _pointer = null;
    setState(() => _knob = Offset.zero);
    widget.onChanged(0, 0);
    final quick = DateTime.now().difference(_downAt).inMilliseconds < 180;
    final press = widget.onPressChanged;
    if (quick && !_moved && press != null) {
      press(true);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      press(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final s = widget.size;
    final knob = s * 0.42;
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) {
        if (_pointer != null) return;
        _pointer = e.pointer;
        _downAt = DateTime.now();
        _moved = false;
        _update(e.localPosition);
      },
      onPointerMove: (e) {
        if (e.pointer == _pointer) _update(e.localPosition);
      },
      onPointerUp: (e) {
        if (e.pointer == _pointer) _release();
      },
      onPointerCancel: (e) {
        if (e.pointer == _pointer) _release();
      },
      child: SizedBox(
        width: s,
        height: s,
        child: Stack(children: [
          Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: scheme.surfaceContainerHigh,
              border: Border.all(color: scheme.outlineVariant, width: 2),
            ),
          ),
          Positioned(
            left: s / 2 - knob / 2 + _knob.dx * (s - knob) / 2,
            top: s / 2 - knob / 2 + _knob.dy * (s - knob) / 2,
            child: Container(
              width: knob,
              height: knob,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _pointer != null ? scheme.primary : scheme.surfaceContainerHighest,
                boxShadow: const [BoxShadow(blurRadius: 8, color: Colors.black38)],
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Eight-way D-pad you can slide across.
class DPad extends StatefulWidget {
  const DPad({super.key, required this.size, required this.onChanged});

  final double size;
  final void Function(bool up, bool down, bool left, bool right) onChanged;

  @override
  State<DPad> createState() => _DPadState();
}

class _DPadState extends State<DPad> {
  (bool, bool, bool, bool) _dir = (false, false, false, false);
  int? _pointer;

  void _set((bool, bool, bool, bool) d) {
    if (d == _dir) return;
    setState(() => _dir = d);
    widget.onChanged(d.$1, d.$2, d.$3, d.$4);
  }

  void _from(Offset local) {
    final r = widget.size / 2;
    final v = local - Offset(r, r);
    if (v.distance < r * 0.18) {
      _set((false, false, false, false));
      return;
    }
    // Eight 45 degree sectors starting at "right".
    final angle = (math.atan2(v.dy, v.dx) * 180 / math.pi + 360 + 22.5) % 360;
    final sector = angle ~/ 45; // 0 right, 1 down-right, 2 down, ...
    const map = [
      (false, false, false, true),
      (false, true, false, true),
      (false, true, false, false),
      (false, true, true, false),
      (false, false, true, false),
      (true, false, true, false),
      (true, false, false, false),
      (true, false, false, true),
    ];
    _set(map[sector]);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final s = widget.size;
    final arm = s / 3;
    Widget part(bool on, Alignment a, IconData icon) => Align(
          alignment: a,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 50),
            width: arm,
            height: arm,
            decoration: BoxDecoration(
              color: on ? scheme.primary : scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: on ? scheme.onPrimary : scheme.onSurfaceVariant),
          ),
        );
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) {
        _pointer ??= e.pointer;
        if (e.pointer == _pointer) _from(e.localPosition);
      },
      onPointerMove: (e) {
        if (e.pointer == _pointer) _from(e.localPosition);
      },
      onPointerUp: (e) {
        if (e.pointer == _pointer) {
          _pointer = null;
          _set((false, false, false, false));
        }
      },
      onPointerCancel: (e) {
        if (e.pointer == _pointer) {
          _pointer = null;
          _set((false, false, false, false));
        }
      },
      child: SizedBox(
        width: s,
        height: s,
        child: Stack(children: [
          part(_dir.$1, Alignment.topCenter, Icons.arrow_drop_up),
          part(_dir.$2, Alignment.bottomCenter, Icons.arrow_drop_down),
          part(_dir.$3, Alignment.centerLeft, Icons.arrow_left),
          part(_dir.$4, Alignment.centerRight, Icons.arrow_right),
        ]),
      ),
    );
  }
}
