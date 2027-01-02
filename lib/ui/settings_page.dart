import 'package:material_ui/material_ui.dart';

import '../hid/hid.dart';
import '../settings.dart';
import '../text/typing.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    final hid = Hid.instance;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListenableBuilder(
        listenable: Listenable.merge([s, hid]),
        builder: (context, _) => ListView(
          children: [
            const _Header('Touchpad'),
            ListTile(
              title: const Text('Pointer speed'),
              subtitle: Slider(
                value: s.pointerSpeed,
                min: 0.3,
                max: 3.0,
                divisions: 27,
                label: s.pointerSpeed.toStringAsFixed(1),
                onChanged: (v) => s.update((x) => x.pointerSpeed = v),
              ),
            ),
            SwitchListTile(
              title: const Text('Pointer acceleration'),
              subtitle: const Text('Fast swipes move further'),
              value: s.acceleration,
              onChanged: (v) => s.update((x) => x.acceleration = v),
            ),
            SwitchListTile(
              title: const Text('Natural scrolling'),
              subtitle: const Text('Content follows your fingers'),
              value: s.naturalScroll,
              onChanged: (v) => s.update((x) => x.naturalScroll = v),
            ),
            SwitchListTile(
              title: const Text('Tap to click'),
              value: s.tapToClick,
              onChanged: (v) => s.update((x) => x.tapToClick = v),
            ),
            ListTile(
              title: const Text('Air mouse speed'),
              subtitle: Slider(
                value: s.gyroSpeed,
                min: 0.3,
                max: 3.0,
                divisions: 27,
                label: s.gyroSpeed.toStringAsFixed(1),
                onChanged: (v) => s.update((x) => x.gyroSpeed = v),
              ),
            ),
            const _Header('Gamepad'),
            ListTile(
              title: const Text('Stick dead zone'),
              subtitle: Slider(
                value: s.stickDeadZone,
                min: 0,
                max: 0.3,
                divisions: 30,
                label: '${(s.stickDeadZone * 100).round()}%',
                onChanged: (v) => s.update((x) => x.stickDeadZone = v),
              ),
            ),
            const _Header('Snippets'),
            ListTile(
              title: const Text('Typing speed'),
              subtitle: const Text('Slow it down if a TV or remote desktop drops letters'),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: SegmentedButton<TypingSpeed>(
                segments: [
                  for (final sp in TypingSpeed.values) ButtonSegment(value: sp, label: Text(sp.label)),
                ],
                selected: {s.typingSpeed},
                onSelectionChanged: (v) => s.update((x) => x.typingSpeed = v.first),
              ),
            ),
            const _Header('Keep awake'),
            SwitchListTile(
              title: const Text('Keep the device awake'),
              subtitle: Text(
                hid.state.keepAwake
                    ? 'Sends a tiny nudge when nothing has been sent for ${_interval(hid.state.keepAwakeInterval)}. '
                        'Works with the app in the background. Uses a little more battery.'
                    : 'Stops the connected device from sleeping or locking while you aren\'t using it',
              ),
              value: hid.state.keepAwake,
              onChanged: (v) => hid.setKeepAwake(
                on: v,
                seconds: hid.state.keepAwakeInterval,
                method: hid.state.keepAwakeMethod,
              ),
            ),
            if (hid.state.keepAwake) ...[
              ListTile(
                title: const Text('Nudge after'),
                trailing: DropdownButton<int>(
                  value: hid.state.keepAwakeInterval,
                  underline: const SizedBox.shrink(),
                  items: [
                    for (final sec in const [30, 60, 120, 240])
                      DropdownMenuItem(value: sec, child: Text(_interval(sec))),
                  ],
                  onChanged: (v) => hid.setKeepAwake(
                    on: true,
                    seconds: v ?? 60,
                    method: hid.state.keepAwakeMethod,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                child: SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'mouse', label: Text('Mouse nudge'), icon: Icon(Icons.mouse_outlined)),
                    ButtonSegment(value: 'key', label: Text('Shift key'), icon: Icon(Icons.keyboard_outlined)),
                  ],
                  selected: {hid.state.keepAwakeMethod},
                  onSelectionChanged: (v) => hid.setKeepAwake(
                    on: true,
                    seconds: hid.state.keepAwakeInterval,
                    method: v.first,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Text(
                  'The mouse nudge moves the pointer one step and back. Use Shift key on a TV, where a mouse move shows a pointer.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
            const _Header('Connection'),
            SwitchListTile(
              title: const Text('Reconnect automatically'),
              subtitle: const Text(
                'Connect to the last device when the app starts or the link drops',
              ),
              value: hid.state.autoReconnect,
              onChanged: hid.setAutoReconnect,
            ),
            const _Header('General'),
            SwitchListTile(
              title: const Text('Vibration on press'),
              value: s.haptics,
              onChanged: (v) => s.update((x) => x.haptics = v),
            ),
            ListTile(
              leading: const Icon(Icons.bluetooth),
              title: const Text('Bluetooth settings'),
              subtitle: const Text('Unpair devices or rename this phone'),
              onTap: hid.openBluetoothSettings,
            ),
            ListTile(
              leading: const Icon(Icons.stop_circle_outlined),
              title: Text(
                hid.state.serviceRunning
                    ? 'Stop the HID service'
                    : 'Start the HID service',
              ),
              subtitle: const Text(
                'Stopping disconnects and removes this phone\'s keyboard and mouse profile until you start it again. '
                'On a Mac this can mean pairing again.',
              ),
              onTap: hid.state.serviceRunning
                  ? hid.stopService
                  : hid.startService,
            ),
            AboutListTile(
              icon: const Icon(Icons.info_outline),
              applicationName: 'BT HID',
              aboutBoxChildren: [
                Text(
                  'HID descriptor version ${hid.state.raw['descriptorVersion'] ?? '?'}. '
                  'If a new version changes it, remove the phone on each device and pair again.',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

String _interval(int seconds) =>
    seconds < 60 ? '$seconds seconds' : (seconds == 60 ? '1 minute' : '${seconds ~/ 60} minutes');

class _Header extends StatelessWidget {
  const _Header(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
    child: Text(
      text,
      style: Theme.of(context).textTheme.titleSmall
          ?.copyWith(color: Theme.of(context).colorScheme.primary),
    ),
  );
}
