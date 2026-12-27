import 'package:bthid/main.dart';
import 'package:bthid/ui/pairing_wizard.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('app builds and shows setup and navigation', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const BtHidApp());
    await tester.pump();
    expect(find.text('Devices'), findsOneWidget);
    // Visit every tab without a native side; nothing should throw.
    for (final tab in ['Touchpad', 'Keyboard', 'Gamepad', 'Remote']) {
      await tester.tap(find.byTooltip(tab).evaluate().isNotEmpty ? find.byTooltip(tab) : find.text(tab));
      await tester.pumpAndSettle();
    }
    expect(find.text('No device connected'), findsOneWidget);
  });

  testWidgets('pairing wizard shows per-OS steps', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: PairingWizard()));
    expect(find.text('What are you connecting to?'), findsOneWidget);
    await tester.tap(find.text('Linux'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Pair from your Linux'), findsOneWidget);
    expect(find.textContaining('bluetoothctl'), findsOneWidget);
  });
}
