import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../hid/hid.dart';
import '../settings.dart';
import 'troubleshoot.dart';

/// Guided pairing: pick the kind of device, make the phone visible, pair from the
/// other side (or search from the phone), then connect and confirm.
class PairingWizard extends StatefulWidget {
  const PairingWizard({super.key});

  /// Returns true when a device ended up connected.
  static Future<bool?> open(BuildContext context) =>
      Navigator.of(context)
          .push<bool>(MaterialPageRoute(builder: (_) => const PairingWizard()));

  @override
  State<PairingWizard> createState() => _PairingWizardState();
}

enum _Step { chooseOs, pair, connecting, done, failed }

class _PairingWizardState extends State<PairingWizard> {
  final _hid = Hid.instance;
  late final Set<String> _knownAtStart = _hid.state.hosts
      .map((h) => h.address)
      .toSet();
  _Step _step = _Step.chooseOs;
  HostOs? _os;
  bool _searchMode = false;
  String? _newHost;
  Timer? _nudge;

  @override
  void initState() {
    super.initState();
    // Clears any earlier "just paired" or failure marker so only new events count.
    _hid.clearError();
    _hid.addListener(_onState);
  }

  @override
  void dispose() {
    _hid.removeListener(_onState);
    _nudge?.cancel();
    if (_hid.state.discovering) _hid.stopDiscovery();
    super.dispose();
  }

  void _onState() {
    final s = _hid.state;
    if (!mounted) return;
    switch (_step) {
      case _Step.pair:
        // A newly bonded device appeared: that's the one the user just paired.
        final fresh = s.hosts
            .where((h) => !_knownAtStart.contains(h.address))
            .toList();
        final target =
            s.lastPaired ?? (fresh.isNotEmpty ? fresh.first.address : null);
        if (target != null) {
          _newHost = target;
          setState(() => _step = _Step.connecting);
          // The service connects by itself after pairing; nudge it if it hasn't started.
          _nudge = Timer(const Duration(seconds: 5), () {
            final now = _hid.state;
            if (now.connected != target &&
                now.connecting != target &&
                now.pending != target) {
              _hid.connect(target);
            }
          });
        }
      case _Step.connecting:
        if (s.connected != null && s.connected == _newHost) {
          if (_os != null) AppSettings.instance.setOsFor(_newHost!, _os!.name);
          setState(() => _step = _Step.done);
        } else if (s.failedHost != null && s.failedHost == _newHost) {
          setState(() => _step = _Step.failed);
        }
      default:
        break;
    }
    setState(() {});
  }

  void _choose(HostOs os) {
    setState(() {
      _os = os;
      _step = _Step.pair;
    });
    _hid.makeDiscoverable(300);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Add a device')),
      body: SafeArea(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          child: KeyedSubtree(key: ValueKey(_step), child: _body(context)),
        ),
      ),
    );
  }

  Widget _body(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final s = _hid.state;
    switch (_step) {
      case _Step.chooseOs:
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text('What are you connecting to?', style: t.headlineSmall),
            const SizedBox(height: 6),
            Text(
              'The steps differ a little on each system.',
              style: t.bodyMedium,
            ),
            const SizedBox(height: 20),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.5,
              children: [
                for (final os in HostOs.values)
                  _OsTile(os: os, onTap: () => _choose(os)),
              ],
            ),
          ],
        );

      case _Step.pair:
        final os = _os!;
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            _StepHeader(step: 1, of: 2, title: 'Pair from your ${os.label}'),
            const SizedBox(height: 16),
            _PhoneBeacon(name: s.phoneName, visible: s.discoverable),
            const SizedBox(height: 20),
            Card.outlined(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(os.icon),
                    const SizedBox(width: 12),
                    Expanded(child: Text(os.pairSteps)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Waiting for pairing… Accept the code on this phone when it pops up.',
                    style: t.bodyMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (!s.discoverable)
              TextButton.icon(
                onPressed: () => _hid.makeDiscoverable(300),
                icon: const Icon(Icons.visibility),
                label: const Text('Make the phone visible again'),
              ),
            const Divider(height: 32),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.search),
              title: const Text('Can\'t see the phone there?'),
              subtitle: const Text(
                'Search from this phone instead. Make the other device visible first.',
              ),
              trailing: Switch(
                value: _searchMode,
                onChanged: (v) {
                  setState(() => _searchMode = v);
                  v ? _hid.startDiscovery() : _hid.stopDiscovery();
                },
              ),
            ),
            if (_searchMode) ...[
              if (s.discovering) const LinearProgressIndicator(),
              for (final h in s.found)
                ListTile(
                  leading: Icon(_iconFor(h.kind)),
                  title: Text(h.name),
                  subtitle: Text(h.address),
                  trailing: FilledButton.tonal(
                    onPressed: () => _hid.pair(h.address),
                    child: const Text('Pair'),
                  ),
                ),
              if (!s.discovering && s.found.isEmpty)
                TextButton(
                  onPressed: _hid.startDiscovery,
                  child: const Text('Search again'),
                ),
            ],
          ],
        );

      case _Step.connecting:
        final h = s.hostByAddress(_newHost);
        return _Centered(
          children: [
            const SizedBox(
              width: 72,
              height: 72,
              child: CircularProgressIndicator(strokeWidth: 5),
            ),
            const SizedBox(height: 24),
            _StepHeader(
              step: 2,
              of: 2,
              title: 'Connecting to ${h?.name ?? 'your device'}',
            ),
            const SizedBox(height: 8),
            Text(
              s.attempt > 1
                  ? 'Try ${s.attempt} of 4. Some computers need a few seconds after pairing.'
                  : 'Paired. Opening the keyboard and mouse link…',
              textAlign: TextAlign.center,
            ),
          ],
        );

      case _Step.done:
        final h = s.hostByAddress(_newHost);
        return _Centered(
          children: [
            Icon(
              Icons.check_circle,
              size: 88,
              color: Colors.greenAccent.shade400,
            ),
            const SizedBox(height: 20),
            Text(
              'Connected to ${h?.name ?? 'your device'}',
              style: t.headlineSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            const Text(
              'Next time, open the app and tap the device to connect, or it reconnects on its own.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 28),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Start using it'),
            ),
          ],
        );

      case _Step.failed:
        final h = s.hostByAddress(_newHost);
        return _Centered(
          children: [
            Icon(
              Icons.link_off,
              size: 72,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(height: 20),
            Text(
              '${h?.name ?? 'The device'} paired but didn\'t accept the connection',
              style: t.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () {
                setState(() => _step = _Step.connecting);
                if (_newHost != null) _hid.connect(_newHost!);
              },
              child: const Text('Try again'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => TroubleshootSheet.show(context, host: h),
              child: const Text('How to fix it'),
            ),
          ],
        );
    }
  }
}

IconData _iconFor(String kind) => switch (kind) {
  'laptop' => Icons.laptop,
  'computer' => Icons.desktop_windows_outlined,
  'tablet' => Icons.tablet,
  'tv' => Icons.tv,
  'phone' => Icons.smartphone,
  'audio' => Icons.headphones,
  'wearable' => Icons.watch,
  'peripheral' => Icons.keyboard,
  _ => Icons.devices_other,
};

IconData iconForKind(String kind) => _iconFor(kind);

class _OsTile extends StatelessWidget {
  const _OsTile({required this.os, required this.onTap});

  final HostOs os;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(os.icon, size: 34, color: scheme.primary),
            const SizedBox(height: 10),
            Text(os.label, style: Theme.of(context).textTheme.titleSmall),
          ],
        ),
      ),
    );
  }
}

class _StepHeader extends StatelessWidget {
  const _StepHeader({
    required this.step,
    required this.of,
    required this.title,
  });

  final int step;
  final int of;
  final String title;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          'STEP $step OF $of',
          style: t.labelMedium?.copyWith(
            color: Theme.of(context).colorScheme.primary,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 6),
        Text(title, style: t.headlineSmall, textAlign: TextAlign.center),
      ],
    );
  }
}

/// Big pulsing badge with the name the other device will show for this phone.
class _PhoneBeacon extends StatefulWidget {
  const _PhoneBeacon({required this.name, required this.visible});

  final String? name;
  final bool visible;

  @override
  State<_PhoneBeacon> createState() => _PhoneBeaconState();
}

class _PhoneBeaconState extends State<_PhoneBeacon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Column(
      children: [
        SizedBox(
          width: 140,
          height: 140,
          child: AnimatedBuilder(
            animation: _c,
            builder: (context, _) => Stack(
              alignment: Alignment.center,
              children: [
                if (widget.visible)
                  for (final offset in [0.0, 0.5])
                    Opacity(
                      opacity:
                          (1 - ((_c.value + offset) % 1)).clamp(0.0, 1.0) * 0.5,
                      child: Container(
                        width: 70 + 70 * ((_c.value + offset) % 1),
                        height: 70 + 70 * ((_c.value + offset) % 1),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: scheme.primary,
                        ),
                      ),
                    ),
                CircleAvatar(
                  radius: 36,
                  backgroundColor: scheme.primaryContainer,
                  child: Icon(
                    Icons.smartphone,
                    size: 34,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          widget.visible ? 'Look for this phone:' : 'Phone is not visible',
          style: t.bodyMedium,
        ),
        const SizedBox(height: 4),
        Text(
          widget.name ?? 'this phone',
          style: t.titleLarge?.copyWith(fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}

class _Centered extends StatelessWidget {
  const _Centered({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(28),
      child: Column(mainAxisSize: MainAxisSize.min, children: children),
    ),
  );
}
