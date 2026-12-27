import 'package:material_ui/material_ui.dart';

import '../../hid/hid.dart';
import '../home.dart';

/// Dims a control page and offers to pick a device while nothing is connected.
class NotConnectedGate extends StatelessWidget {
  const NotConnectedGate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Hid.instance,
      builder: (context, _) {
        final s = Hid.instance.state;
        final connected = s.isConnected;
        return Stack(children: [
          Positioned.fill(
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 200),
              opacity: connected ? 1 : 0.3,
              child: IgnorePointer(ignoring: !connected, child: child),
            ),
          ),
          if (!connected)
            Center(
              child: Card.filled(
                margin: const EdgeInsets.all(32),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon(s.busy ? Icons.bluetooth_searching : Icons.bluetooth_disabled, size: 36),
                    const SizedBox(height: 10),
                    Text(s.busy ? 'Connecting…' : 'No device connected',
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 12),
                    if (!s.busy)
                      FilledButton(
                        onPressed: () => showHostSwitcher(context),
                        child: const Text('Choose a device'),
                      ),
                  ]),
                ),
              ),
            ),
        ]);
      },
    );
  }
}
