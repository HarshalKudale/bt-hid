import 'package:material_ui/material_ui.dart';

import '../hid/hid.dart';
import '../settings.dart';
import 'typing.dart';

/// Types [text] on the connected device at the chosen speed, with a Stop
/// button while long text is going out. Returns false if nothing was sent.
Future<bool> sendText(BuildContext context, String text, {String? what}) async {
  final hid = Hid.instance;
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (!hid.state.isConnected) {
    messenger?.showSnackBar(const SnackBar(content: Text('Connect a device first.')));
    return false;
  }
  final clean = normalizeForTyping(text);
  if (clean.isEmpty) return false;
  final speed = AppSettings.instance.typingSpeed;
  final r = await hid.typeTimed(clean, speed.intervalMs);
  if (messenger == null) return true;
  messenger.hideCurrentSnackBar();
  final skipped = r.skipped > 0
      ? ' ${r.skipped} character${r.skipped == 1 ? '' : 's'} skipped (not on a US layout).'
      : '';
  final name = what == null ? 'Typing' : 'Typing $what';
  if (r.duration > const Duration(milliseconds: 1500)) {
    messenger.showSnackBar(SnackBar(
      content: Text('$name…$skipped'),
      duration: r.duration + const Duration(milliseconds: 500),
      action: SnackBarAction(label: 'Stop', onPressed: hid.stopTyping),
    ));
  } else if (skipped.isNotEmpty) {
    messenger.showSnackBar(SnackBar(content: Text(skipped.trim()), duration: const Duration(seconds: 3)));
  }
  return true;
}
