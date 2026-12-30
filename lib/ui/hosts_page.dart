import 'package:material_ui/material_ui.dart';

import '../hid/hid.dart';
import 'pairing_wizard.dart';
import 'troubleshoot.dart';

/// The Devices tab: what's connected now, your devices, and adding new ones.
class HostsPage extends StatefulWidget {
  const HostsPage({super.key, required this.onConnected});

  /// Called when a device connects from this page, to move on to the controls.
  final VoidCallback onConnected;

  @override
  State<HostsPage> createState() => _HostsPageState();
}

class _HostsPageState extends State<HostsPage> {
  bool _userConnecting = false;

  @override
  void initState() {
    super.initState();
    Hid.instance.addListener(_onChange);
  }

  @override
  void dispose() {
    Hid.instance.removeListener(_onChange);
    super.dispose();
  }

  void _onChange() {
    final s = Hid.instance.state;
    if (_userConnecting && s.isConnected) {
      _userConnecting = false;
      widget.onConnected();
    }
    if (s.failedHost != null) _userConnecting = false;
  }

  void _connect(String address) {
    _userConnecting = true;
    Hid.instance.connect(address);
  }

  Future<void> _addDevice() async {
    final ok = await PairingWizard.open(context);
    if (ok == true) widget.onConnected();
  }

  @override
  Widget build(BuildContext context) {
    final hid = Hid.instance;
    return ListenableBuilder(
      listenable: hid,
      builder: (context, _) {
        final s = hid.state;
        final hosts = s.hosts.where((h) => h.isHost).toList();
        final others = s.hosts.where((h) => !h.isHost).toList();
        final failed = s.hostByAddress(s.failedHost);
        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              sliver: SliverList.list(
                children: [
                  if (!s.ready) SetupCard(state: s),
                  if (s.ready) ...[
                    _StatusHero(
                      state: s,
                      onConnect: _connect,
                      onAdd: _addDevice,
                    ),
                    if (failed != null)
                      _FailureCard(
                        host: failed,
                        onRetry: () => _connect(failed.address),
                      ),
                    if (s.error != null && failed == null)
                      _ErrorBanner(message: s.error!),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Text(
                          'My devices',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const Spacer(),
                        TextButton.icon(
                          onPressed: _addDevice,
                          icon: const Icon(Icons.add),
                          label: const Text('Add device'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                  ],
                ],
              ),
            ),
            if (s.ready)
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: hosts.isEmpty
                    ? SliverToBoxAdapter(child: _EmptyHosts(onAdd: _addDevice))
                    : SliverList.separated(
                        itemCount: hosts.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, i) => HostTile(
                          host: hosts[i],
                          state: s,
                          onConnect: _connect,
                        ),
                      ),
              ),
            if (s.ready && others.isNotEmpty)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                sliver: SliverToBoxAdapter(
                  child: Card.outlined(
                    clipBehavior: Clip.antiAlias,
                    child: ExpansionTile(
                      shape: const Border(),
                      leading: const Icon(Icons.headphones_outlined),
                      title: const Text('Other Bluetooth devices'),
                      subtitle: Text(
                        '${others.length} paired, like headphones or watches',
                      ),
                      children: [
                        for (final h in others)
                          HostTile(
                            host: h,
                            state: s,
                            onConnect: _connect,
                            compact: true,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            if (s.ready)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                sliver: SliverToBoxAdapter(
                  child: Row(
                    children: [
                      Icon(
                        Icons.info_outline,
                        size: 16,
                        color: Theme.of(context).colorScheme.outline,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'One device connects at a time. Tap another to switch; it takes a second or two.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                      TextButton(
                        onPressed: () => TroubleshootSheet.show(context),
                        child: const Text('Help'),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Big card at the top: connected, connecting, or ready to reconnect.
class _StatusHero extends StatelessWidget {
  const _StatusHero({
    required this.state,
    required this.onConnect,
    required this.onAdd,
  });

  final HidState state;
  final void Function(String address) onConnect;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final s = state;
    final scheme = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final connected = s.hostByAddress(s.connected);
    final busyAddr = s.pending ?? s.connecting;
    final busy = s.hostByAddress(busyAddr);
    final last = s.hostByAddress(s.lastHost);

    final IconData icon;
    final String eyebrow;
    final String title;
    final Widget action;
    final bool live;
    if (connected != null) {
      icon = iconForKind(connected.kind);
      eyebrow = 'CONNECTED';
      title = connected.name;
      live = true;
      action = OutlinedButton.icon(
        onPressed: Hid.instance.disconnect,
        icon: const Icon(Icons.link_off, size: 18),
        label: const Text('Disconnect'),
      );
    } else if (busyAddr != null) {
      icon = iconForKind(busy?.kind ?? 'unknown');
      eyebrow = s.attempt > 1
          ? 'CONNECTING · TRY ${s.attempt} OF 4'
          : 'CONNECTING';
      title = busy?.name ?? 'Your device';
      live = false;
      action = TextButton(
        onPressed: Hid.instance.disconnect,
        child: const Text('Cancel'),
      );
    } else if (last != null) {
      icon = iconForKind(last.kind);
      eyebrow = 'NOT CONNECTED';
      title = last.name;
      live = false;
      action = FilledButton.icon(
        onPressed: () => onConnect(last.address),
        icon: const Icon(Icons.link, size: 18),
        label: const Text('Reconnect'),
      );
    } else {
      icon = Icons.add_link;
      eyebrow = 'READY';
      title = 'Connect your first device';
      live = false;
      action = FilledButton.icon(
        onPressed: onAdd,
        icon: const Icon(Icons.add, size: 18),
        label: const Text('Add device'),
      );
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: live
              ? [scheme.primaryContainer, scheme.tertiaryContainer]
              : [scheme.surfaceContainerHigh, scheme.surfaceContainerHighest],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _PulseIcon(icon: icon, active: live, busy: busyAddr != null),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      eyebrow,
                      style: t.labelSmall?.copyWith(
                        letterSpacing: 1.3,
                        color: live
                            ? Colors.greenAccent.shade400
                            : scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      title,
                      style: t.titleLarge,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (live) ...[
            const SizedBox(height: 14),
            const Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _Pill(Icons.keyboard_outlined, 'Keyboard'),
                _Pill(Icons.mouse_outlined, 'Mouse'),
                _Pill(Icons.sports_esports_outlined, 'Gamepad'),
                _Pill(Icons.music_note_outlined, 'Media'),
              ],
            ),
          ],
          const SizedBox(height: 16),
          Align(alignment: Alignment.centerRight, child: action),
        ],
      ),
    );
  }
}

class _PulseIcon extends StatefulWidget {
  const _PulseIcon({
    required this.icon,
    required this.active,
    required this.busy,
  });

  final IconData icon;
  final bool active;
  final bool busy;

  @override
  State<_PulseIcon> createState() => _PulseIconState();
}

class _PulseIconState extends State<_PulseIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: 64,
      height: 64,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (widget.busy)
            const SizedBox(
              width: 64,
              height: 64,
              child: CircularProgressIndicator(strokeWidth: 3),
            ),
          if (widget.active)
            AnimatedBuilder(
              animation: _c,
              builder: (context, _) => Container(
                width: 52 + 12 * _c.value,
                height: 52 + 12 * _c.value,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.greenAccent.withValues(
                    alpha: 0.25 * (1 - _c.value),
                  ),
                ),
              ),
            ),
          CircleAvatar(
            radius: 26,
            backgroundColor: widget.active
                ? scheme.primary
                : scheme.surfaceContainerLowest,
            child: Icon(
              widget.icon,
              color: widget.active ? scheme.onPrimary : scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill(this.icon, this.label);

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14),
          const SizedBox(width: 5),
          Text(label, style: Theme.of(context).textTheme.labelMedium),
        ],
      ),
    );
  }
}

/// Shown when a device refused the connection after several tries.
class _FailureCard extends StatelessWidget {
  const _FailureCard({required this.host, required this.onRetry});

  final Host host;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Card(
      margin: const EdgeInsets.only(top: 12),
      color: scheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.link_off, color: scheme.onErrorContainer),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '${host.name} didn\'t accept the connection',
                    style: t.titleSmall?.copyWith(
                      color: scheme.onErrorContainer,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Dismiss',
                  icon: Icon(Icons.close, color: scheme.onErrorContainer),
                  onPressed: Hid.instance.clearError,
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(left: 34, right: 8),
              child: Text(
                'Check that its Bluetooth is on. If it keeps refusing, it has no keyboard details for this phone, because it paired or last connected while this app wasn\'t running. Tap How to fix.',
                style: t.bodySmall?.copyWith(color: scheme.onErrorContainer),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => TroubleshootSheet.show(context, host: host),
                  child: const Text('How to fix'),
                ),
                FilledButton.tonal(
                  onPressed: onRetry,
                  child: const Text('Try again'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyHosts extends StatelessWidget {
  const _EmptyHosts({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        children: [
          Icon(Icons.devices, size: 40, color: scheme.outline),
          const SizedBox(height: 10),
          const Text(
            'No computers or TVs paired yet',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          FilledButton.tonalIcon(
            onPressed: onAdd,
            icon: const Icon(Icons.add),
            label: const Text('Add device'),
          ),
        ],
      ),
    );
  }
}

String _ago(DateTime? t) {
  if (t == null) return 'Not connected from this app yet';
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'Used just now';
  if (d.inHours < 1) return 'Used ${d.inMinutes} min ago';
  if (d.inDays < 1) return 'Used ${d.inHours} h ago';
  if (d.inDays < 30) return 'Used ${d.inDays} d ago';
  return 'Used a while ago';
}

/// One paired device. Tap to connect or switch; long-press for options.
class HostTile extends StatelessWidget {
  const HostTile({
    super.key,
    required this.host,
    required this.state,
    this.onConnect,
    this.compact = false,
  });

  final Host host;
  final HidState state;
  final void Function(String address)? onConnect;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final hid = Hid.instance;
    final scheme = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final isConnected = state.connected == host.address;
    final isBusy =
        state.connecting == host.address || state.pending == host.address;
    final failed = state.failedHost == host.address;
    final subtitle = isConnected
        ? 'Connected'
        : isBusy
        ? (state.attempt > 1
              ? 'Connecting… try ${state.attempt} of 4'
              : 'Connecting…')
        : failed
        ? 'Didn\'t accept the connection'
        : _ago(host.lastConnected);

    void tap() {
      if (isConnected || isBusy) return;
      (onConnect ?? hid.connect)(host.address);
      if (compact) Navigator.of(context).maybePop();
    }

    final trailing = isBusy
        ? const SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          )
        : isConnected
        ? Icon(Icons.check_circle, color: Colors.greenAccent.shade400)
        : Icon(
            state.isConnected ? Icons.swap_horiz : Icons.link,
            color: scheme.outline,
          );

    if (compact) {
      return ListTile(
        leading: Icon(iconForKind(host.kind)),
        title: Text(host.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(subtitle),
        trailing: trailing,
        onTap: tap,
      );
    }

    return Material(
      color: isConnected
          ? scheme.secondaryContainer
          : scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: tap,
        onLongPress: () => _menu(context),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 16, 12),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: isConnected
                      ? scheme.primary
                      : scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(
                  iconForKind(host.kind),
                  color: isConnected
                      ? scheme.onPrimary
                      : scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      host.name,
                      style: t.titleMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: t.bodySmall?.copyWith(
                        color: failed ? scheme.error : scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              trailing,
            ],
          ),
        ),
      ),
    );
  }

  void _menu(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(iconForKind(host.kind)),
              title: Text(host.name),
              subtitle: Text(host.address),
            ),
            ListTile(
              leading: const Icon(Icons.build_outlined),
              title: const Text('Fix connection problems'),
              onTap: () {
                Navigator.pop(context);
                TroubleshootSheet.show(context, host: host);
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
          ],
        ),
      ),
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
    final (
      IconData icon,
      String title,
      String body,
      Widget? action,
      bool progress,
    ) = switch (s) {
      HidState(hasAdapter: false) => (
        Icons.bluetooth_disabled,
        'No Bluetooth on this phone',
        'This app needs Bluetooth to act as a keyboard or mouse.',
        null,
        false,
      ),
      HidState(missingPermissions: final m) when m.isNotEmpty => (
        Icons.bluetooth_searching,
        'Allow Bluetooth access',
        'The app needs "Nearby devices" to pair and connect, and notifications to show which device you are controlling.',
        FilledButton(onPressed: hid.setUp, child: const Text('Allow')),
        false,
      ),
      HidState(btEnabled: false) => (
        Icons.bluetooth,
        'Turn on Bluetooth',
        'Bluetooth is off.',
        FilledButton(
          onPressed: hid.enableBluetooth,
          child: const Text('Turn on'),
        ),
        false,
      ),
      HidState(profileAvailable: false) => (
        Icons.block,
        'This phone can\'t act as a Bluetooth keyboard',
        '${s.error ?? 'Its software does not include Android\'s Bluetooth HID Device profile.'} '
            'Some manufacturers turn it off, and there is no workaround without root.',
        OutlinedButton(
          onPressed: hid.startService,
          child: const Text('Check again'),
        ),
        false,
      ),
      HidState(serviceRunning: false) => (
        Icons.play_circle_outline,
        'Start the HID service',
        'Keeps the connection alive while the screen is off.',
        FilledButton(onPressed: hid.startService, child: const Text('Start')),
        false,
      ),
      _ => (
        Icons.hourglass_top,
        'Getting ready…',
        s.error ?? 'Registering this phone as a Bluetooth keyboard, mouse and gamepad.',
        null,
        true,
      ),
    };
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 26,
            backgroundColor: scheme.primaryContainer,
            child: Icon(icon, color: scheme.onPrimaryContainer),
          ),
          const SizedBox(height: 14),
          Text(title, style: t.titleLarge),
          const SizedBox(height: 6),
          Text(body, style: t.bodyMedium),
          if (progress) ...[
            const SizedBox(height: 16),
            const LinearProgressIndicator(),
          ],
          if (action != null) ...[
            const SizedBox(height: 16),
            Align(alignment: Alignment.centerRight, child: action),
          ],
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
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Icon(Icons.error_outline, color: scheme.onErrorContainer),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                message,
                style: TextStyle(color: scheme.onErrorContainer),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
