import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

  /// 'auto' uses real multi-touch when the host turns it on; 'classic' always uses
  /// the phone-side touchpad with shortcut gestures.
  String touchpadMode = 'auto';

  /// Which system each host runs (HostOs name), keyed by Bluetooth address.
  Map<String, String> hostOs = {};

  String? osFor(String? address) => address == null ? null : hostOs[address];

  void setOsFor(String address, String os) =>
      update((s) => s.hostOs = {...s.hostOs, address: os});

  Future<void> load() async {
    final p = _prefs = await SharedPreferences.getInstance();
    pointerSpeed = p.getDouble('pointerSpeed') ?? pointerSpeed;
    acceleration = p.getBool('acceleration') ?? acceleration;
    naturalScroll = p.getBool('naturalScroll') ?? naturalScroll;
    tapToClick = p.getBool('tapToClick') ?? tapToClick;
    haptics = p.getBool('haptics') ?? haptics;
    stickDeadZone = p.getDouble('stickDeadZone') ?? stickDeadZone;
    gyroSpeed = p.getDouble('gyroSpeed') ?? gyroSpeed;
    touchpadMode = p.getString('touchpadMode') ?? touchpadMode;
    final os = p.getString('hostOs');
    if (os != null) hostOs = Map<String, String>.from(jsonDecode(os) as Map);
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
      p.setString('touchpadMode', touchpadMode);
      p.setString('hostOs', jsonEncode(hostOs));
    }
    notifyListeners();
  }
}
