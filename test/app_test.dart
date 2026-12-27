import 'package:bthid/main.dart';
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
}
