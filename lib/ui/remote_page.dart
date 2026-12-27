import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../hid/hid.dart';
import '../hid/usages.dart';
import '../settings.dart';
import 'widgets/not_connected.dart';

/// Media keys, TV navigation, presenter controls and power.
class RemotePage extends StatelessWidget {
  const RemotePage({super.key});

  @override
  Widget build(BuildContext context) {
    final hid = Hid.instance;
    final t = Theme.of(context).textTheme;
    return NotConnectedGate(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          const SizedBox(height: 8),
          _TvPad(),
          const SizedBox(height: 16),
          Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
            _HoldConsumer(icon: Icons.arrow_back, label: 'Back', usage: Consumer.back),
            _HoldConsumer(icon: Icons.home_outlined, label: 'Home', usage: Consumer.home),
            _RoundButton(icon: Icons.menu, label: 'Menu', onTap: () => hid.tap(HidKey.menu)),
            _HoldConsumer(icon: Icons.search, label: 'Search', usage: Consumer.search),
          ]),
          const SizedBox(height: 20),
          Text('Media', style: t.titleSmall),
          const SizedBox(height: 10),
          Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
            _HoldConsumer(icon: Icons.skip_previous, usage: Consumer.prevTrack),
            _HoldConsumer(icon: Icons.fast_rewind, usage: Consumer.rewind),
            _HoldConsumer(icon: Icons.play_arrow, usage: Consumer.playPause, big: true),
            _HoldConsumer(icon: Icons.fast_forward, usage: Consumer.fastForward),
            _HoldConsumer(icon: Icons.skip_next, usage: Consumer.nextTrack),
          ]),
          const SizedBox(height: 14),
          Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
            _HoldConsumer(icon: Icons.volume_down, label: 'Vol −', usage: Consumer.volumeDown),
            _HoldConsumer(icon: Icons.volume_off, label: 'Mute', usage: Consumer.mute),
            _HoldConsumer(icon: Icons.volume_up, label: 'Vol +', usage: Consumer.volumeUp),
            _HoldConsumer(icon: Icons.stop, label: 'Stop', usage: Consumer.stop),
          ]),
          const SizedBox(height: 14),
          Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
            _HoldConsumer(icon: Icons.brightness_low, label: 'Dimmer', usage: Consumer.brightnessDown),
            _HoldConsumer(icon: Icons.brightness_high, label: 'Brighter', usage: Consumer.brightnessUp),
            _HoldConsumer(icon: Icons.public, label: 'Browser', usage: Consumer.browser),
            _HoldConsumer(icon: Icons.calculate_outlined, label: 'Calc', usage: Consumer.calculator),
          ]),
          const SizedBox(height: 20),
          Text('Presenter', style: t.titleSmall),
          const SizedBox(height: 10),
          Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
            _RoundButton(icon: Icons.slideshow, label: 'Start', onTap: () => hid.tap(HidKey.fn(5))),
            _RoundButton(icon: Icons.chevron_left, label: 'Previous', onTap: () => hid.tap(HidKey.pageUp)),
            _RoundButton(icon: Icons.chevron_right, label: 'Next', onTap: () => hid.tap(HidKey.pageDown), big: true),
            _RoundButton(icon: Icons.tonality, label: 'Blank', onTap: () => hid.tap(HidKey.letter('b'))),
            _RoundButton(icon: Icons.close, label: 'End', onTap: () => hid.tap(HidKey.escape)),
          ]),
          const SizedBox(height: 20),
          Text('Power', style: t.titleSmall),
          const SizedBox(height: 10),
          Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
            _RoundButton(icon: Icons.bedtime_outlined, label: 'Sleep', onTap: () => hid.system(SystemBit.sleep)),
            _RoundButton(icon: Icons.wb_sunny_outlined, label: 'Wake', onTap: () => hid.system(SystemBit.wake)),
            _RoundButton(
              icon: Icons.power_settings_new,
              label: 'Power off',
              onTap: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (c) => AlertDialog(
                    title: const Text('Send power off?'),
                    content: const Text('Most computers then show their shut-down menu or turn off.'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
                      FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Send')),
                    ],
                  ),
                );
                if (ok == true) hid.system(SystemBit.powerDown);
              },
            ),
          ]),
        ],
      ),
    );
  }
}

/// TV-style D-pad: arrow keys around an OK (Enter) button.
class _TvPad extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget arrow(IconData icon, int usage, Alignment a) => Align(
          alignment: a,
          child: _HoldKey(usage: usage, child: Icon(icon, size: 40)),
        );
    return Center(
      child: Container(
        width: 240,
        height: 240,
        decoration: BoxDecoration(shape: BoxShape.circle, color: scheme.surfaceContainerHigh),
        child: Stack(children: [
          arrow(Icons.keyboard_arrow_up, HidKey.up, const Alignment(0, -0.82)),
          arrow(Icons.keyboard_arrow_down, HidKey.down, const Alignment(0, 0.82)),
          arrow(Icons.keyboard_arrow_left, HidKey.left, const Alignment(-0.82, 0)),
          arrow(Icons.keyboard_arrow_right, HidKey.right, const Alignment(0.82, 0)),
          Center(
            child: _HoldKey(
              usage: HidKey.enter,
              child: Container(
                width: 92,
                height: 92,
                alignment: Alignment.center,
                decoration: BoxDecoration(shape: BoxShape.circle, color: scheme.primaryContainer),
                child: Text('OK', style: TextStyle(fontWeight: FontWeight.w700, color: scheme.onPrimaryContainer)),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Keyboard key held for as long as the finger stays on it (the host repeats).
class _HoldKey extends StatelessWidget {
  const _HoldKey({required this.usage, required this.child});

  final int usage;
  final Widget child;

  @override
  Widget build(BuildContext context) => Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) {
          if (AppSettings.instance.haptics) HapticFeedback.selectionClick();
          Hid.instance.key(usage, true);
        },
        onPointerUp: (_) => Hid.instance.key(usage, false),
        onPointerCancel: (_) => Hid.instance.key(usage, false),
        child: Padding(padding: const EdgeInsets.all(8), child: child),
      );
}

/// Media key held while pressed, so volume keeps changing while you hold it.
class _HoldConsumer extends StatefulWidget {
  const _HoldConsumer({required this.icon, required this.usage, this.label, this.big = false});

  final IconData icon;
  final int usage;
  final String? label;
  final bool big;

  @override
  State<_HoldConsumer> createState() => _HoldConsumerState();
}

class _HoldConsumerState extends State<_HoldConsumer> {
  bool _down = false;

  void _set(bool d) {
    if (d == _down) return;
    setState(() => _down = d);
    if (d && AppSettings.instance.haptics) HapticFeedback.lightImpact();
    Hid.instance.consumer(widget.usage, d);
  }

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (_) => _set(true),
        onPointerUp: (_) => _set(false),
        onPointerCancel: (_) => _set(false),
        child: _ButtonFace(icon: widget.icon, label: widget.label, big: widget.big, pressed: _down),
      );
}

class _RoundButton extends StatefulWidget {
  const _RoundButton({required this.icon, required this.onTap, this.label, this.big = false});

  final IconData icon;
  final String? label;
  final VoidCallback onTap;
  final bool big;

  @override
  State<_RoundButton> createState() => _RoundButtonState();
}

class _RoundButtonState extends State<_RoundButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (_) {
          setState(() => _down = true);
          if (AppSettings.instance.haptics) HapticFeedback.lightImpact();
        },
        onPointerUp: (_) {
          setState(() => _down = false);
          widget.onTap();
        },
        onPointerCancel: (_) => setState(() => _down = false),
        child: _ButtonFace(icon: widget.icon, label: widget.label, big: widget.big, pressed: _down),
      );
}

class _ButtonFace extends StatelessWidget {
  const _ButtonFace({required this.icon, required this.pressed, this.label, this.big = false});

  final IconData icon;
  final String? label;
  final bool big;
  final bool pressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final size = big ? 68.0 : 54.0;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      AnimatedContainer(
        duration: const Duration(milliseconds: 70),
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: pressed ? scheme.primary : (big ? scheme.primaryContainer : scheme.surfaceContainerHighest),
        ),
        child: Icon(icon, size: big ? 34 : 26, color: pressed ? scheme.onPrimary : scheme.onSurfaceVariant),
      ),
      if (label != null) ...[
        const SizedBox(height: 6),
        Text(label!, style: Theme.of(context).textTheme.labelSmall),
      ],
    ]);
  }
}
