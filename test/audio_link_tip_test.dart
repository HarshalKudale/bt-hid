import 'package:bthid/hid/hid.dart';
import 'package:bthid/ui/widgets/audio_link_tip.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('tip shows for a host with a stuck audio link and stays dismissed', (tester) async {
    final stuck = HidState(const {'audioLinkHost': 'AA:BB', 'audioLinkName': 'linux-pc'});
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: AudioLinkTip(state: stuck))));
    await tester.pump();
    expect(find.textContaining('linked your phone\'s sound to linux-pc'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pump();
    expect(find.textContaining('linux-pc'), findsNothing);
  });

  testWidgets('nothing shows without a stuck audio link', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: AudioLinkTip(state: HidState(const {})))));
    await tester.pump();
    expect(find.byType(Card), findsNothing);
  });
}
