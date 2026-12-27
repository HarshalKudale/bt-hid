import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../hid/hid.dart';

/// One-time tip when Android has also linked the phone to a host for audio
/// and wouldn't let the app undo it. Android remembers the switch per device,
/// so once it is off for a host this never shows again for it.
class AudioLinkTip extends StatefulWidget {
  const AudioLinkTip({super.key, required this.state});

  final HidState state;

  @override
  State<AudioLinkTip> createState() => _AudioLinkTipState();
}

class _AudioLinkTipState extends State<AudioLinkTip> {
  static const _key = 'audioTipDismissed';
  Set<String> _dismissed = const {};

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (mounted) setState(() => _dismissed = (p.getStringList(_key) ?? const []).toSet());
    });
  }

  Future<void> _dismiss(String address) async {
    setState(() => _dismissed = {..._dismissed, address});
    final p = await SharedPreferences.getInstance();
    await p.setStringList(_key, _dismissed.toList());
  }

  @override
  Widget build(BuildContext context) {
    final address = widget.state.audioLinkHost;
    if (address == null || _dismissed.contains(address)) return const SizedBox.shrink();
    final name = widget.state.audioLinkName ?? 'this device';
    final scheme = Theme.of(context).colorScheme;
    return Card.filled(
      color: scheme.tertiaryContainer,
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
            'Android also linked your phone\'s sound to $name',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(color: scheme.onTertiaryContainer),
          ),
          const SizedBox(height: 4),
          Text(
            'That pulls sound away from your earbuds. Android doesn\'t let apps turn it off, so do it once: '
            'in Bluetooth settings tap the gear next to $name, turn off Media audio and Calls, and leave '
            'Input device on. Android remembers it for $name.',
            style: TextStyle(color: scheme.onTertiaryContainer),
          ),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            TextButton(onPressed: () => _dismiss(address), child: const Text('Done')),
            FilledButton.tonal(
              onPressed: Hid.instance.openBluetoothSettings,
              child: const Text('Bluetooth settings'),
            ),
          ]),
        ]),
      ),
    );
  }
}
