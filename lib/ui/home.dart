import 'package:material_ui/material_ui.dart';

import '../hid/hid.dart';
import 'gamepad_page.dart';
import 'hosts_page.dart';
import 'keyboard_page.dart';
import 'remote_page.dart';
import 'settings_page.dart';
import 'snippets_page.dart';
import 'touchpad_page.dart';
import 'voice_sheet.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _index = 0;

  static const _destinations = [
    NavigationDestination(icon: Icon(Icons.devices_outlined), selectedIcon: Icon(Icons.devices), label: 'Devices'),
    NavigationDestination(icon: Icon(Icons.touch_app_outlined), selectedIcon: Icon(Icons.touch_app), label: 'Touchpad'),
    NavigationDestination(icon: Icon(Icons.keyboard_outlined), selectedIcon: Icon(Icons.keyboard), label: 'Keyboard'),
    NavigationDestination(icon: Icon(Icons.sports_esports_outlined), selectedIcon: Icon(Icons.sports_esports), label: 'Gamepad'),
    NavigationDestination(icon: Icon(Icons.settings_remote_outlined), selectedIcon: Icon(Icons.settings_remote), label: 'Remote'),
  ];

  @override
  Widget build(BuildContext context) {
    final hid = Hid.instance;
    return ListenableBuilder(
      listenable: hid,
      builder: (context, _) {
        final s = hid.state;
        // Once a host connects from the Devices page, jump to the touchpad.
        return Scaffold(
          appBar: AppBar(
            titleSpacing: 12,
            title: HostChip(state: s, onTap: () => showHostSwitcher(context)),
            actions: [
              IconButton(
                tooltip: 'Voice typing',
                icon: const Icon(Icons.mic_none),
                onPressed: () => showVoiceSheet(context),
              ),
              IconButton(
                tooltip: 'Snippets',
                icon: const Icon(Icons.bookmarks_outlined),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const SnippetsPage()),
                ),
              ),
              IconButton(
                tooltip: 'Settings',
                icon: const Icon(Icons.tune),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const SettingsPage()),
                ),
              ),
            ],
          ),
          body: AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            child: KeyedSubtree(
              key: ValueKey(_index),
              child: switch (_index) {
                0 => HostsPage(onConnected: () => setState(() => _index = 1)),
                1 => const TouchpadPage(),
                2 => const KeyboardPage(),
                3 => const GamepadLauncher(),
                _ => const RemotePage(),
              },
            ),
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _index,
            onDestinationSelected: (i) => setState(() => _index = i),
            destinations: _destinations,
            labelBehavior: NavigationDestinationLabelBehavior.onlyShowSelected,
          ),
        );
      },
    );
  }
}

/// Shows which host the phone is controlling; tap to switch.
class HostChip extends StatelessWidget {
  const HostChip({super.key, required this.state, required this.onTap});

  final HidState state;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (label, color) = switch (state) {
      HidState(isConnected: true) => (state.connectedName ?? 'Connected', Colors.greenAccent),
      HidState(busy: true) => ('Connecting…', Colors.amberAccent),
      HidState(ready: true) => ('Not connected', scheme.outline),
      _ => ('Setup needed', scheme.error),
    };
    return Material(
      color: scheme.surfaceContainerHigh,
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                width: 9,
                height: 9,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Text(label, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleSmall),
              ),
              const SizedBox(width: 4),
              const Icon(Icons.expand_more, size: 18),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bottom sheet listing hosts for one-tap switching.
void showHostSwitcher(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (context) => ListenableBuilder(
      listenable: Hid.instance,
      builder: (context, _) {
        final s = Hid.instance.state;
        final hosts = s.hosts;
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text('Switch device', style: Theme.of(context).textTheme.titleMedium),
              ),
              if (hosts.isEmpty)
                const ListTile(title: Text('No paired devices yet. Add one on the Devices tab.')),
              for (final h in hosts)
                HostTile(host: h, state: s, compact: true),
              if (s.isConnected)
                ListTile(
                  leading: const Icon(Icons.link_off),
                  title: const Text('Disconnect'),
                  onTap: () {
                    Hid.instance.disconnect();
                    Navigator.pop(context);
                  },
                ),
            ],
          ),
        );
      },
    ),
  );
}
