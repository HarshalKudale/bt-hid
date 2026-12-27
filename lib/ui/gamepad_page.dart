import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../hid/hid.dart';
import '../hid/usages.dart';
import '../logic/gamepad_state.dart';
import '../settings.dart';
import 'widgets/joystick.dart';
import 'widgets/not_connected.dart';

/// Tab content: explains the gamepad and opens it full screen in landscape.
class GamepadLauncher extends StatelessWidget {
  const GamepadLauncher({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return NotConnectedGate(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Icon(Icons.sports_esports, size: 72, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 12),
          Text('Gamepad', style: t.headlineSmall, textAlign: TextAlign.center),
          const SizedBox(height: 8),
          const Text(
            'Two sticks, D-pad, A B X Y, bumpers, analog triggers, Start, Select and Home. '
            'Opens full screen in landscape.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => const GamepadScreen()),
            ),
            icon: const Icon(Icons.open_in_full),
            label: const Text('Open gamepad'),
          ),
          const SizedBox(height: 24),
          Card.outlined(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Works with Android and Google TV, Linux, Steam, emulators, browser games and '
                'Windows games that accept DirectInput controllers. Windows games that only accept '
                'Xbox controllers need Steam Input. macOS sees it in Steam, SDL and browser games, '
                'not in games built only for Apple\'s controller support. iPad does not accept generic gamepads.',
                style: t.bodySmall,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Full-screen landscape gamepad.
class GamepadScreen extends StatefulWidget {
  const GamepadScreen({super.key});

  @override
  State<GamepadScreen> createState() => _GamepadScreenState();
}

class _GamepadScreenState extends State<GamepadScreen> {
  final _pad = GamepadState();
  final _hid = Hid.instance;

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  @override
  void dispose() {
    _pad.reset();
    _send();
    SystemChrome.setPreferredOrientations([]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  void _send() => _hid.gamepad(_pad.pack());

  void _button(int bit, bool down) {
    if (down && AppSettings.instance.haptics) HapticFeedback.lightImpact();
    _pad.setButton(bit, down);
    _send();
  }

  void _trigger(bool left, bool down) {
    if (down && AppSettings.instance.haptics) HapticFeedback.mediumImpact();
    if (left) {
      _pad.lt = down ? 1 : 0;
    } else {
      _pad.rt = down ? 1 : 0;
    }
    _send();
  }

  @override
  Widget build(BuildContext context) {
    final dz = AppSettings.instance.stickDeadZone;
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(builder: (context, box) {
          final stick = (box.maxHeight * 0.42).clamp(110.0, 200.0);
          final face = (box.maxHeight * 0.15).clamp(44.0, 72.0);
          return Stack(children: [
            // Shoulders
            Positioned(left: 12, top: 8, child: Row(children: [
              _Shoulder(label: 'LT', onChanged: (d) => _trigger(true, d)),
              const SizedBox(width: 8),
              _Shoulder(label: 'LB', onChanged: (d) => _button(PadButton.lb, d)),
            ])),
            Positioned(right: 12, top: 8, child: Row(children: [
              _Shoulder(label: 'RB', onChanged: (d) => _button(PadButton.rb, d)),
              const SizedBox(width: 8),
              _Shoulder(label: 'RT', onChanged: (d) => _trigger(false, d)),
            ])),
            // Left stick
            Positioned(
              left: box.maxWidth * 0.06,
              top: box.maxHeight * 0.18,
              child: Joystick(
                size: stick,
                onChanged: (x, y) {
                  final (ax, ay) = applyDeadZone(x, y, dz);
                  _pad
                    ..lx = ax
                    ..ly = ay;
                  _send();
                },
                onPressChanged: (d) => _button(PadButton.l3, d),
              ),
            ),
            // D-pad
            Positioned(
              left: box.maxWidth * 0.24,
              bottom: 12,
              child: DPad(
                size: stick * 0.8,
                onChanged: (u, d, l, r) {
                  _pad
                    ..up = u
                    ..down = d
                    ..left = l
                    ..right = r;
                  if (AppSettings.instance.haptics) HapticFeedback.selectionClick();
                  _send();
                },
              ),
            ),
            // Face buttons
            Positioned(
              right: box.maxWidth * 0.06,
              top: box.maxHeight * 0.16,
              child: SizedBox(
                width: face * 3,
                height: face * 3,
                child: Stack(children: [
                  Align(alignment: Alignment.topCenter, child: _Face(label: 'Y', color: Colors.amber, size: face, onChanged: (d) => _button(PadButton.y, d))),
                  Align(alignment: Alignment.centerLeft, child: _Face(label: 'X', color: Colors.lightBlueAccent, size: face, onChanged: (d) => _button(PadButton.x, d))),
                  Align(alignment: Alignment.centerRight, child: _Face(label: 'B', color: Colors.redAccent, size: face, onChanged: (d) => _button(PadButton.b, d))),
                  Align(alignment: Alignment.bottomCenter, child: _Face(label: 'A', color: Colors.greenAccent, size: face, onChanged: (d) => _button(PadButton.a, d))),
                ]),
              ),
            ),
            // Right stick
            Positioned(
              right: box.maxWidth * 0.24,
              bottom: 12,
              child: Joystick(
                size: stick * 0.9,
                onChanged: (x, y) {
                  final (ax, ay) = applyDeadZone(x, y, dz);
                  _pad
                    ..rx = ax
                    ..ry = ay;
                  _send();
                },
                onPressChanged: (d) => _button(PadButton.r3, d),
              ),
            ),
            // Centre buttons
            Align(
              alignment: const Alignment(0, -0.35),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                _Small(icon: Icons.view_agenda_outlined, tooltip: 'Select', onChanged: (d) => _button(PadButton.select, d)),
                const SizedBox(width: 14),
                _Small(icon: Icons.radio_button_checked, tooltip: 'Home', onChanged: (d) => _button(PadButton.home, d)),
                const SizedBox(width: 14),
                _Small(icon: Icons.menu, tooltip: 'Start', onChanged: (d) => _button(PadButton.start, d)),
              ]),
            ),
            Align(
              alignment: const Alignment(0, 0.25),
              child: ListenableBuilder(
                listenable: _hid,
                builder: (context, _) => Text(
                  _hid.state.connectedName ?? 'Not connected',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(color: Theme.of(context).colorScheme.outline),
                ),
              ),
            ),
            Positioned(
              top: 4,
              left: 0,
              right: 0,
              child: Center(
                child: IconButton(
                  tooltip: 'Close gamepad',
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
            ),
          ]);
        }),
      ),
    );
  }
}

/// Holds a button down while a finger is on it.
class _Hold extends StatefulWidget {
  const _Hold({required this.onChanged, required this.builder});

  final ValueChanged<bool> onChanged;
  final Widget Function(bool down) builder;

  @override
  State<_Hold> createState() => _HoldState();
}

class _HoldState extends State<_Hold> {
  int _fingers = 0;

  void _set(int delta) {
    final was = _fingers > 0;
    _fingers = (_fingers + delta).clamp(0, 10);
    final now = _fingers > 0;
    if (was != now) {
      setState(() {});
      widget.onChanged(now);
    }
  }

  @override
  Widget build(BuildContext context) => Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) => _set(1),
        onPointerUp: (_) => _set(-1),
        onPointerCancel: (_) => _set(-1),
        child: widget.builder(_fingers > 0),
      );
}

class _Face extends StatelessWidget {
  const _Face({required this.label, required this.color, required this.size, required this.onChanged});

  final String label;
  final Color color;
  final double size;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => _Hold(
        onChanged: onChanged,
        builder: (down) => AnimatedContainer(
          duration: const Duration(milliseconds: 60),
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: down ? color : color.withValues(alpha: 0.16),
            border: Border.all(color: color.withValues(alpha: 0.8), width: 2),
          ),
          child: Text(label,
              style: TextStyle(fontSize: size * 0.38, fontWeight: FontWeight.w700, color: down ? Colors.black : color)),
        ),
      );
}

class _Shoulder extends StatelessWidget {
  const _Shoulder({required this.label, required this.onChanged});

  final String label;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return _Hold(
      onChanged: onChanged,
      builder: (down) => AnimatedContainer(
        duration: const Duration(milliseconds: 60),
        width: 76,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: down ? scheme.primary : scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(label, style: TextStyle(fontWeight: FontWeight.w700, color: down ? scheme.onPrimary : scheme.onSurface)),
      ),
    );
  }
}

class _Small extends StatelessWidget {
  const _Small({required this.icon, required this.tooltip, required this.onChanged});

  final IconData icon;
  final String tooltip;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: _Hold(
        onChanged: onChanged,
        builder: (down) => AnimatedContainer(
          duration: const Duration(milliseconds: 60),
          width: 48,
          height: 34,
          decoration: BoxDecoration(
            color: down ? scheme.primary : scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(17),
          ),
          child: Icon(icon, size: 18, color: down ? scheme.onPrimary : scheme.onSurfaceVariant),
        ),
      ),
    );
  }
}
