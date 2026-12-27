import 'package:material_ui/material_ui.dart';

import '../hid/hid.dart';
import '../settings.dart';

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
            const _Header('Connection'),
            SwitchListTile(
              title: const Text('Reconnect on start'),
              subtitle: const Text(
                'Connect to the last device when the app starts',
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
