import 'package:material_ui/material_ui.dart';

import '../hid/hid.dart';

/// Setup checks, paired hosts with one-tap connect/switch, and pairing.
class HostsPage extends StatefulWidget {
  const HostsPage({super.key, required this.onConnected});

  final VoidCallback onConnected;

  @override
  State<HostsPage> createState() => _HostsPageState();
}

class _HostsPageState extends State<HostsPage> {
  String? _wasConnected;

  @override
  void initState() {
    super.initState();
    _wasConnected = Hid.instance.state.connected;
    Hid.instance.addListener(_onChange);
  }

  @override
  void dispose() {
    Hid.instance.removeListener(_onChange);
    super.dispose();
  }

  void _onChange() {
    final now = Hid.instance.state.connected;
    if (now != null && now != _wasConnected) widget.onConnected();
    _wasConnected = now;
  }

  @override
  Widget build(BuildContext context) {
    final hid = Hid.instance;
    return ListenableBuilder(
      listenable: hid,
      builder: (context, _) {
        final s = hid.state;
        final used = s.hosts.where((h) => h.used).toList();
        final others = s.hosts.where((h) => !h.used).toList();
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            SetupCard(state: s),
            if (s.error != null) _ErrorBanner(message: s.error!),
            if (s.ready) ...[
              const _SectionTitle('Your devices'),
              if (used.isEmpty)
                const _Hint('Devices you control show up here. Pair one below, then tap it to connect.'),
              for (final h in used) HostTile(host: h, state: s),
              if (used.isNotEmpty)
                const _Hint('One device is connected at a time. Tap another to switch; it takes a second or two.'),
              const _SectionTitle('Add a device'),
              _PairCard(state: s),
              if (others.isNotEmpty) ...[
                const _SectionTitle('Other paired devices'),
                const _Hint('Paired with this phone but never used as a keyboard or mouse. Tap one to try.'),
                for (final h in others) HostTile(host: h, state: s),
              ],
            ],
          ],
        );
      },
    );
  }
}

/// Walks the user through permissions, Bluetooth and the HID profile check.
class SetupCard extends StatelessWidget {
  const SetupCard({super.key, required this.state});

  final HidState state;

  @override
  Widget build(BuildContext context) {
    final hid = Hid.instance;
    final s = state;
    if (s.ready) return const SizedBox.shrink();

    final Widget child;
    if (!s.hasAdapter) {
      child = const _SetupStep(
        icon: Icons.bluetooth_disabled,
        title: 'No Bluetooth on this phone',
        body: 'This app needs Bluetooth to act as a keyboard or mouse.',
      );
    } else if (s.missingPermissions.isNotEmpty) {
      child = _SetupStep(
        icon: Icons.bluetooth_searching,
        title: 'Allow Bluetooth access',
        body: 'The app needs "Nearby devices" to pair and connect, and notifications to show which device you are controlling.',
        action: FilledButton(onPressed: hid.setUp, child: const Text('Allow')),
      );
    } else if (!s.btEnabled) {
      child = _SetupStep(
        icon: Icons.bluetooth,
        title: 'Turn on Bluetooth',
        body: 'Bluetooth is off.',
        action: FilledButton(onPressed: hid.enableBluetooth, child: const Text('Turn on')),
      );
    } else if (s.profileAvailable == false) {
      child = _SetupStep(
        icon: Icons.block,
        title: 'This phone can\'t act as a Bluetooth keyboard',
        body: 'Its software does not include Android\'s Bluetooth HID Device profile. Some manufacturers turn it off. '
            'There is no workaround without root.',
        action: OutlinedButton(onPressed: hid.startService, child: const Text('Check again')),
      );
    } else if (!s.serviceRunning) {
      child = _SetupStep(
        icon: Icons.play_circle_outline,
        title: 'Start the HID service',
        body: 'Keeps the connection alive while the screen is off.',
        action: FilledButton(onPressed: hid.startService, child: const Text('Start')),
      );
    } else {
      child = const _SetupStep(
        icon: Icons.hourglass_top,
        title: 'Getting ready…',
        body: 'Registering this phone as a Bluetooth keyboard, mouse and gamepad.',
        progress: true,
      );
    }
    return Card.filled(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(padding: const EdgeInsets.all(16), child: child),
    );
  }
}

class _SetupStep extends StatelessWidget {
  const _SetupStep({required this.icon, required this.title, required this.body, this.action, this.progress = false});

  final IconData icon;
  final String title;
  final String body;
  final Widget? action;
  final bool progress;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Icon(icon, size: 28, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 12),
          Expanded(child: Text(title, style: t.titleMedium)),
        ]),
        const SizedBox(height: 8),
        Text(body, style: t.bodyMedium),
        if (progress) ...[const SizedBox(height: 12), const LinearProgressIndicator()],
        if (action != null) ...[const SizedBox(height: 12), Align(alignment: Alignment.centerRight, child: action)],
      ],
    );
  }
}

class HostTile extends StatelessWidget {
  const HostTile({super.key, required this.host, required this.state, this.compact = false});

  final Host host;
  final HidState state;
  final bool compact;

  IconData get _icon => switch (host.kind) {
        'computer' => Icons.laptop,
        'tv' => Icons.tv,
        'phone' => Icons.smartphone,
        'wearable' => Icons.watch,
        _ => Icons.devices_other,
      };

  @override
  Widget build(BuildContext context) {
    final hid = Hid.instance;
    final scheme = Theme.of(context).colorScheme;
    final isConnected = state.connected == host.address;
    final isBusy = state.connecting == host.address || state.pending == host.address;
    final subtitle = isConnected
        ? 'Connected'
        : isBusy
            ? 'Connecting…'
            : state.isConnected
                ? 'Tap to switch'
                : 'Tap to connect';

    final tile = ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: CircleAvatar(
        backgroundColor: isConnected ? scheme.primaryContainer : scheme.surfaceContainerHighest,
        foregroundColor: isConnected ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
        child: Icon(_icon),
      ),
      title: Text(host.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(subtitle),
      trailing: isBusy
          ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5))
          : isConnected
              ? IconButton(tooltip: 'Disconnect', icon: const Icon(Icons.link_off), onPressed: hid.disconnect)
              : null,
      onTap: () {
        if (!isConnected) hid.connect(host.address);
        if (compact) Navigator.of(context).maybePop();
      },
      onLongPress: compact ? null : () => _menu(context),
    );
    if (compact) return tile;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      clipBehavior: Clip.antiAlias,
      color: isConnected ? scheme.secondaryContainer.withValues(alpha: 0.5) : null,
      child: tile,
    );
  }

  void _menu(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(title: Text(host.name), subtitle: Text(host.address)),
          if (host.used)
            ListTile(
              leading: const Icon(Icons.visibility_off_outlined),
              title: const Text('Hide from Your devices'),
              onTap: () {
                Hid.instance.forget(host.address);
                Navigator.pop(context);
              },
            ),
          ListTile(
            leading: const Icon(Icons.bluetooth),
            title: const Text('Unpair in Bluetooth settings'),
            onTap: () {
              Navigator.pop(context);
              Hid.instance.openBluetoothSettings();
            },
          ),
        ]),
      ),
    );
  }
}

class _PairCard extends StatelessWidget {
  const _PairCard({required this.state});

  final HidState state;

  @override
  Widget build(BuildContext context) {
    final hid = Hid.instance;
    final s = state;
    final t = Theme.of(context).textTheme;
    return Card.outlined(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Pair from the computer or TV', style: t.titleSmall),
            const SizedBox(height: 6),
            const Text('Make this phone visible, then add it from the other device\'s Bluetooth settings. '
                'The phone connects as a keyboard and mouse once pairing finishes.'),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              FilledButton.tonalIcon(
                onPressed: () => hid.makeDiscoverable(),
                icon: Icon(s.discoverable ? Icons.visibility : Icons.visibility_outlined),
                label: Text(s.discoverable ? 'Visible now' : 'Make phone visible'),
              ),
              TextButton(onPressed: () => _guide(context), child: const Text('How to pair')),
            ]),
            const Divider(height: 28),
            Text('Or search from the phone', style: t.titleSmall),
            const SizedBox(height: 6),
            const Text('For devices that can\'t search for phones. The other device must be visible too.'),
            const SizedBox(height: 10),
            FilledButton.tonalIcon(
              onPressed: s.discovering ? hid.stopDiscovery : hid.startDiscovery,
              icon: s.discovering
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.search),
              label: Text(s.discovering ? 'Searching… tap to stop' : 'Search for devices'),
            ),
            for (final h in s.found)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.bluetooth),
                title: Text(h.name),
                subtitle: Text(h.address),
                trailing: TextButton(onPressed: () => hid.pair(h.address), child: const Text('Pair')),
              ),
          ],
        ),
      ),
    );
  }

  void _guide(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => const PairingGuide(),
    );
  }
}

class PairingGuide extends StatelessWidget {
  const PairingGuide({super.key});

  static const _steps = <(String, IconData, String)>[
    ('Windows', Icons.laptop_windows,
        'Settings → Bluetooth & devices → Add device → Bluetooth → pick this phone. '
            'Confirm the code on both screens. If nothing happens after pairing, tap the PC in this app to connect.'),
    ('macOS', Icons.laptop_mac,
        'System Settings → Bluetooth → find this phone under Nearby Devices → Connect. '
            'Then tap the Mac in this app.'),
    ('Linux', Icons.computer,
        'Open Bluetooth settings (or run bluetoothctl, then scan on and pair <address>), pair the phone, then tap it in this app.'),
    ('Android TV / Google TV', Icons.tv,
        'Settings → Remotes & accessories → Pair accessory. If the TV does not list the phone, use "Search for devices" here instead.'),
    ('iPad', Icons.tablet_mac,
        'Settings → Bluetooth → tap this phone. Keyboard and touchpad work; iPadOS does not accept generic gamepads.'),
  ];

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      builder: (context, controller) => ListView(
        controller: controller,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          Text('How to pair', style: t.titleLarge),
          const SizedBox(height: 8),
          const Text('First tap "Make phone visible". Then, on the other device:'),
          const SizedBox(height: 8),
          for (final (os, icon, text) in _steps)
            ListTile(contentPadding: EdgeInsets.zero, leading: Icon(icon), title: Text(os), subtitle: Text(text)),
          const SizedBox(height: 8),
          Text('If a device was paired with an older version of this app and keys or buttons act strangely, '
              'remove the phone on that device and pair again.', style: t.bodySmall),
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: scheme.errorContainer,
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(children: [
          Icon(Icons.error_outline, color: scheme.onErrorContainer),
          const SizedBox(width: 12),
          Expanded(child: Text(message, style: TextStyle(color: scheme.onErrorContainer))),
        ]),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
        child: Text(text, style: Theme.of(context).textTheme.titleSmall?.copyWith(color: Theme.of(context).colorScheme.primary)),
      );
}

class _Hint extends StatelessWidget {
  const _Hint(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
        child: Text(text, style: Theme.of(context).textTheme.bodySmall),
      );
}
