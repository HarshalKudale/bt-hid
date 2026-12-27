import 'package:bthid/main.dart';
import 'package:bthid/settings.dart';
import 'package:bthid/text/snippets.dart';
import 'package:bthid/ui/settings_page.dart';
import 'package:bthid/ui/snippets_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('voice typing and snippets open from the top bar', (tester) async {
    await tester.pumpWidget(const BtHidApp());
    await tester.pump();
    await tester.tap(find.byTooltip('Voice typing'));
    await tester.pumpAndSettle();
    expect(find.text('Voice typing'), findsWidgets);
    expect(find.text('Check first'), findsOneWidget);
    expect(find.text('Type right away'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10)); // close the sheet
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Snippets'));
    await tester.pumpAndSettle();
    expect(find.text('Send once'), findsOneWidget);
    expect(find.text('New snippet'), findsOneWidget);
  });

  testWidgets('a new snippet is saved and listed', (tester) async {
    await SnippetStore.instance.load();
    await tester.pumpWidget(const MaterialApp(home: SnippetsPage()));
    await tester.pump();
    await tester.tap(find.text('New snippet'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Name (optional)'), 'Docs');
    await tester.enterText(find.widgetWithText(TextField, 'Text to type'), 'https://example.com café');
    await tester.pump();
    expect(find.textContaining('will be skipped: é'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Docs'), findsOneWidget);
    expect(SnippetStore.instance.items.single.text, 'https://example.com café');
  });

  testWidgets('settings show typing speed and keep awake', (tester) async {
    await AppSettings.instance.load();
    await tester.pumpWidget(const MaterialApp(home: SettingsPage()));
    await tester.pump();
    await tester.scrollUntilVisible(find.text('Keep the device awake'), 200);
    expect(find.text('Typing speed'), findsOneWidget);
    expect(find.text('Keep the device awake'), findsOneWidget);
  });
}
