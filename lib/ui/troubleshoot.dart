import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../hid/hid.dart';

/// Host operating systems the pairing guide and fixes know about.
enum HostOs {
  windows('Windows', Icons.window),
  mac('Mac', Icons.laptop_mac),
  linux('Linux', Icons.terminal),
  androidTv('Android TV', Icons.tv),
  android('Android tablet', Icons.tablet_android),
  ipad('iPad', Icons.tablet_mac),
  chromeos('Chromebook', Icons.laptop_chromebook);

  const HostOs(this.label, this.icon);

  final String label;
  final IconData icon;

  /// Where to pair from on that device.
  String get pairSteps => switch (this) {
    windows => 'Settings → Bluetooth & devices → Add device → Bluetooth, then pick this phone. Confirm the code on both screens.',
    mac => 'System Settings → Bluetooth. Find this phone under Nearby Devices and click Connect. Confirm the code on both screens.',
    linux => 'Open Bluetooth settings (GNOME, KDE or similar) and pick this phone, or run bluetoothctl and use scan on, then pair and trust with the phone\'s address. Confirm the code on both screens.',
    androidTv => 'Settings → Remotes & accessories (or Bluetooth) → Pair accessory. Pick this phone when it shows up.',
    android =>
      'Settings → Connected devices → Pair new device. Pick this phone.',
    ipad => 'Settings → Bluetooth. Tap this phone under Other Devices. Keyboard and touchpad work; iPad ignores generic gamepads.',
    chromeos =>
      'Quick Settings → Bluetooth → Pair new device. Pick this phone.',
  };

  /// Extra fixes for when pairing works but the connection is refused.
  List<String> get fixes => switch (this) {
    linux => const [
      'Quick fix without pairing again: keep this app open, disconnect the phone in the computer\'s Bluetooth menu, then connect to it from there. The computer re-reads what the phone can do. This app then reconnects by itself; if keys still do nothing, tap Disconnect and Reconnect here.',
      'It comes back if the computer connects to the phone while this app is stopped, because it then forgets the keyboard details. Repeat the quick fix.',
      'With bluetoothctl that is: disconnect, trust and connect, each followed by the phone\'s address (devices lists it).',
      'If bluetoothd was started with "-P input" (some guides suggest it), remove that: it turns off Bluetooth keyboards.',
    ],
    windows => const [
      'In Device Manager, under Bluetooth, make sure nothing for this phone shows a warning sign.',
    ],
    mac => const [
      'In System Settings → Bluetooth, click Connect next to this phone after pairing.',
    ],
    androidTv => const [
      'If the TV doesn\'t list the phone, use "Search from this phone" in Add device instead.',
    ],
    _ => const <String>[],
  };
}

HostOs? guessOs(Host? h) => switch (h?.kind) {
  'tv' => HostOs.androidTv,
  'tablet' => HostOs.android,
  _ => null,
};

/// Explains why a host refused and how to fix it, step by step.
class TroubleshootSheet extends StatefulWidget {
  const TroubleshootSheet({super.key, this.host});

  final Host? host;

  static Future<void> show(BuildContext context, {Host? host}) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => TroubleshootSheet(host: host),
      );

  @override
  State<TroubleshootSheet> createState() => _TroubleshootSheetState();
}

class _TroubleshootSheetState extends State<TroubleshootSheet> {
  late HostOs _os = guessOs(widget.host) ?? HostOs.windows;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final name = widget.host?.name ?? 'the device';
    final steps = <String>[
      'On $name, remove (forget) this phone in its Bluetooth settings.',
      'On this phone, remove $name too. Tap "Open phone Bluetooth settings" below.',
      'Come back here, tap Add device and pair again. Pairing while this app is running is what tells $name that the phone is a keyboard and mouse.',
      ..._os.fixes,
    ];
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.8,
      maxChildSize: 0.95,
      builder: (context, controller) => ListView(
        controller: controller,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
        children: [
          Text('Fix the connection', style: t.headlineSmall),
          const SizedBox(height: 8),
          Text(
            'The usual cause: $name was paired with this phone before the app was set up, '
            'or in a way that skipped the keyboard details. It then refuses the phone as a keyboard. '
            'Pairing again from this app fixes it.',
            style: t.bodyMedium,
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final os in HostOs.values)
                ChoiceChip(
                  avatar: Icon(os.icon, size: 18),
                  label: Text(os.label),
                  selected: _os == os,
                  onSelected: (_) => setState(() => _os = os),
                ),
            ],
          ),
          const SizedBox(height: 16),
          for (final (i, step) in steps.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 13,
                    backgroundColor: scheme.primaryContainer,
                    child: Text(
                      '${i + 1}',
                      style: TextStyle(
                        fontSize: 13,
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(step),
                    ),
                  ),
                ],
              ),
            ),
          if (_os == HostOs.linux) ...[
            const SizedBox(height: 4),
            _Command(
              'bluetoothctl\ndevices\ntrust <phone address>\nconnect <phone address>',
            ),
          ],
          const SizedBox(height: 16),
          FilledButton.tonalIcon(
            onPressed: Hid.instance.openBluetoothSettings,
            icon: const Icon(Icons.bluetooth),
            label: const Text('Open phone Bluetooth settings'),
          ),
        ],
      ),
    );
  }
}

class _Command extends StatelessWidget {
  const _Command(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontFamily: 'monospace', height: 1.5),
            ),
          ),
          IconButton(
            tooltip: 'Copy',
            icon: const Icon(Icons.copy, size: 18),
            onPressed: () => Clipboard.setData(ClipboardData(text: text)),
          ),
        ],
      ),
    );
  }
}
