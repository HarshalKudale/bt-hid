import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'hid/hid.dart';
import 'settings.dart';
import 'ui/home.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppSettings.instance.load();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  runApp(const BtHidApp());
  // If permissions were granted on an earlier run, bring the service up straight away.
  final hid = Hid.instance;
  await hid.refresh();
  if (hid.state.missingPermissions.isEmpty) await hid.startService();
}

class BtHidApp extends StatelessWidget {
  const BtHidApp({super.key});

  static const seed = Color(0xFF3D7BFF);

  @override
  Widget build(BuildContext context) {
    ThemeData theme(Brightness b) {
      final scheme = ColorScheme.fromSeed(seedColor: seed, brightness: b);
      return ThemeData(
        colorScheme: scheme,
        useMaterial3: true,
        visualDensity: VisualDensity.standard,
        pageTransitionsTheme: const PageTransitionsTheme(builders: {
          TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
        }),
      );
    }

    return MaterialApp(
      title: 'BT HID',
      debugShowCheckedModeBanner: false,
      theme: theme(Brightness.light),
      darkTheme: theme(Brightness.dark),
      themeMode: ThemeMode.dark,
      home: const HomeScreen(),
    );
  }
}
