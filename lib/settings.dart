import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'text/typing.dart';

/// User preferences, saved on the phone.
class AppSettings extends ChangeNotifier {
  AppSettings._();
  static final AppSettings instance = AppSettings._();

  SharedPreferences? _prefs;

  double pointerSpeed = 1.0;
  bool acceleration = true;
  bool naturalScroll = false;
  bool tapToClick = true;
  bool haptics = true;
  double stickDeadZone = 0.08;
  double gyroSpeed = 1.0;

  /// Pace for snippets and voice typing.
  TypingSpeed typingSpeed = TypingSpeed.normal;

  /// BCP 47 tag for voice typing, or empty for the phone's language.
  String voiceLanguage = '';

  /// Type each phrase as soon as it is heard instead of showing it for review.
  bool voiceTypeRightAway = false;

  Future<void> load() async {
    final p = _prefs = await SharedPreferences.getInstance();
    pointerSpeed = p.getDouble('pointerSpeed') ?? pointerSpeed;
    acceleration = p.getBool('acceleration') ?? acceleration;
    naturalScroll = p.getBool('naturalScroll') ?? naturalScroll;
    tapToClick = p.getBool('tapToClick') ?? tapToClick;
    haptics = p.getBool('haptics') ?? haptics;
    stickDeadZone = p.getDouble('stickDeadZone') ?? stickDeadZone;
    gyroSpeed = p.getDouble('gyroSpeed') ?? gyroSpeed;
    typingSpeed = TypingSpeed.byName(p.getString('typingSpeed'));
    voiceLanguage = p.getString('voiceLanguage') ?? voiceLanguage;
    voiceTypeRightAway = p.getBool('voiceTypeRightAway') ?? voiceTypeRightAway;
    notifyListeners();
  }

  void update(void Function(AppSettings s) change) {
    change(this);
    final p = _prefs;
    if (p != null) {
      p.setDouble('pointerSpeed', pointerSpeed);
      p.setBool('acceleration', acceleration);
      p.setBool('naturalScroll', naturalScroll);
      p.setBool('tapToClick', tapToClick);
      p.setBool('haptics', haptics);
      p.setDouble('stickDeadZone', stickDeadZone);
      p.setDouble('gyroSpeed', gyroSpeed);
      p.setString('typingSpeed', typingSpeed.name);
      p.setString('voiceLanguage', voiceLanguage);
      p.setBool('voiceTypeRightAway', voiceTypeRightAway);
    }
    notifyListeners();
  }
}
