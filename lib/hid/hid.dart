import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// A Bluetooth device the phone knows about.
class Host {
  Host({
    required this.address,
    required this.name,
    required this.kind,
    required this.used,
    required this.bonded,
    this.isHost = true,
    this.lastConnected,
    this.multitouch = false,
    this.pairedVersion = 1,
  });

  factory Host.fromMap(Map<Object?, Object?> m) => Host(
    address: m['address'] as String,
    name: (m['name'] as String?) ?? (m['address'] as String),
    kind: (m['kind'] as String?) ?? 'unknown',
    used: m['used'] == true,
    bonded: m['bonded'] == true,
    isHost: m['host'] != false,
    multitouch: m['multitouch'] == true,
    pairedVersion: (m['pairedVersion'] as int?) ?? 1,
    lastConnected: switch (m['lastConnected']) {
      final int ms when ms > 0 => DateTime.fromMillisecondsSinceEpoch(ms),
      _ => null,
    },
  );

  final String address;
  final String name;

  /// computer, laptop, tablet, tv, phone, audio, peripheral, wearable, unknown or other
  /// (from the Bluetooth class of device).
  final String kind;

  /// Looks like something that can take keyboard and mouse input.
  final bool isHost;

  /// When the phone last connected to it as a HID device.
  final DateTime? lastConnected;

  /// The host has switched our touchpad to multi-touch mode at some point.
  final bool multitouch;

  /// Descriptor version the host read when it last paired with this app.
  final int pairedVersion;

  /// The phone has connected to this host as a HID device before.
  final bool used;
  final bool bonded;
}

/// Snapshot of everything the native side reports.
class HidState {
  HidState(this.raw);

  final Map<Object?, Object?> raw;

  bool get initialized => raw['initialized'] == true;
  bool get hasAdapter => raw['hasAdapter'] != false;
  bool get btEnabled => raw['btEnabled'] == true;

  /// null while checking, false when the phone's ROM lacks the HID Device profile.
  bool? get profileAvailable => raw['profileAvailable'] as bool?;
  bool get registered => raw['registered'] == true;
  bool get serviceRunning => raw['serviceRunning'] == true;
  String? get connected => raw['connected'] as String?;
  String? get connectedName => raw['connectedName'] as String?;
  String? get connecting => raw['connecting'] as String?;
  String? get pending => raw['pending'] as String?;
  String? get error => raw['error'] as String?;
  int get leds => (raw['leds'] as int?) ?? 0;
  bool get capsLock => leds & 0x02 != 0;
  bool get discovering => raw['discovering'] == true;
  bool get discoverable => raw['discoverable'] == true;
  bool get pairingMode => raw['pairingMode'] == true;
  List<String> get missingPermissions =>
      ((raw['missingPermissions'] as List?) ?? const []).cast<String>();

  List<Host> get hosts => ((raw['hosts'] as List?) ?? const [])
      .map((e) => Host.fromMap(e as Map<Object?, Object?>))
      .toList();

  List<Host> get found => ((raw['found'] as List?) ?? const [])
      .map((e) => Host.fromMap(e as Map<Object?, Object?>))
      .toList();

  String? get failedHost => raw['failedHost'] as String?;
  String? get lastPaired => raw['lastPaired'] as String?;
  int get attempt => (raw['attempt'] as int?) ?? 0;
  String? get lastHost => raw['lastHost'] as String?;
  bool get autoReconnect => raw['autoReconnect'] != false;
  String? get phoneName => raw['phoneName'] as String?;
  bool get gyroAvailable => raw['gyroAvailable'] == true;

  /// The connected host turned on multi-touch for our touchpad this session.
  bool get multitouch => raw['multitouch'] == true;
  int get descriptorVersion => (raw['descriptorVersion'] as int?) ?? 1;

  /// The connected host paired with an older descriptor and should pair again.
  bool get connectedNeedsRepair {
    final h = hostByAddress(connected);
    return h != null && h.pairedVersion < descriptorVersion;
  }

  Host? hostByAddress(String? address) {
    if (address == null) return null;
    for (final h in hosts) {
      if (h.address == address) return h;
    }
    return null;
  }

  bool get isConnected => connected != null;
  bool get busy => connecting != null || pending != null;

  /// Ready to connect: permissions granted, Bluetooth on, HID registered.
  bool get ready => missingPermissions.isEmpty && btEnabled && registered;
}

/// The one link to the Kotlin side. Commands are fire-and-forget so input never
/// waits on a round trip.
class Hid extends ChangeNotifier {
  Hid._() {
    _sub = _events.receiveBroadcastStream().listen((e) {
      state = HidState(e as Map<Object?, Object?>);
      notifyListeners();
    }, onError: (Object e) => debugPrint('hid state stream: $e'));
  }

  static final Hid instance = Hid._();

  static const _control = MethodChannel('bthid/control');
  static const _events = EventChannel('bthid/state');

  // ignore: unused_field
  StreamSubscription<Object?>? _sub;
  HidState state = HidState(const {});

  Future<T?> _call<T>(String method, [Map<String, Object?>? args]) async {
    try {
      return await _control.invokeMethod<T>(method, args);
    } on PlatformException catch (e) {
      debugPrint('hid $method failed: $e');
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  // ---- setup
  Future<bool> requestPermissions() async =>
      (await _call<bool>('requestPermissions')) ?? false;
  Future<bool> startService() async =>
      (await _call<bool>('startService')) ?? false;
  Future<void> stopService() => _call('stopService');
  Future<void> enableBluetooth() => _call('enableBluetooth');
  Future<void> openBluetoothSettings() => _call('openBluetoothSettings');
  Future<void> makeDiscoverable([int seconds = 120]) =>
      _call('makeDiscoverable', {'seconds': seconds});
  Future<void> startDiscovery() => _call('startDiscovery');
  Future<void> stopDiscovery() => _call('stopDiscovery');
  Future<void> pair(String address) => _call('pair', {'address': address});
  Future<void> connect(String address) =>
      _call('connect', {'address': address});
  Future<void> disconnect() => _call('disconnect');
  Future<void> forget(String address) => _call('forget', {'address': address});

  /// Ask for permissions, then start the background service.
  Future<bool> setUp() async {
    final ok = await requestPermissions();
    if (!ok) return false;
    return startService();
  }

  // ---- keyboard
  void key(int usage, bool down) =>
      _call('key', {'usage': usage, 'down': down});
  void tap(int usage, [int modifiers = 0]) =>
      _call('tap', {'usage': usage, 'modifiers': modifiers});

  /// Returns how many characters could not be typed on a US layout.
  Future<int> type(String text) async =>
      (await _call<int>('type', {'text': text})) ?? 0;

  // ---- mouse
  void mouseMove(double dx, double dy) =>
      _call('mouseMove', {'dx': dx, 'dy': dy});
  void mouseButtons(int mask) => _call('mouseButtons', {'mask': mask});
  void scroll(double v, double h) => _call('scroll', {'v': v, 'h': h});

  // ---- consumer and system
  void consumer(int usage, bool down) =>
      _call('consumer', {'usage': usage, 'down': down});
  void consumerTap(int usage) => _call('consumerTap', {'usage': usage});
  void system(int bit) => _call('system', {'bit': bit});

  // ---- gamepad
  void gamepad(List<int> values) => _call('gamepad', {'v': values});

  void releaseAll() => _call('releaseAll');

  /// One multi-touch frame: [id, tip, x, y] per contact in touchpad units.
  void touch(List<int> flat, {bool button = false}) =>
      _call('touch', {'c': flat, 'button': button});

  // ---- air mouse
  Future<bool> gyro(bool on, {double sensitivity = 1.0}) async =>
      (await _call<bool>('gyro', {'on': on, 'sensitivity': sensitivity})) ??
      false;

  Future<void> setAutoReconnect(bool on) =>
      _call('setAutoReconnect', {'on': on});
  Future<void> clearError() => _call('clearError');

  Future<void> refresh() async {
    final s = await _call<Map<Object?, Object?>>('state');
    if (s != null) {
      state = HidState(s);
      notifyListeners();
    }
  }
}
