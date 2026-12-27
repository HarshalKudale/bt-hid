import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Talks to the phone's speech recognizer through the Kotlin side.
class Voice extends ChangeNotifier {
  Voice._() {
    _sub = _events.receiveBroadcastStream().listen(_onEvent, onError: (Object e) => debugPrint('voice: $e'));
  }

  static final Voice instance = Voice._();

  static const _control = MethodChannel('bthid/control');
  static const _events = EventChannel('bthid/voice');

  // ignore: unused_field
  StreamSubscription<Object?>? _sub;

  bool listening = false;

  /// Words heard so far in the current phrase, before the recognizer settles.
  String partial = '';

  /// Loudness from the mic, 0 to 1, for the level ring.
  double level = 0;
  String? error;
  int? errorCode;

  final _finals = StreamController<String>.broadcast();
  final _ends = StreamController<void>.broadcast();

  /// Each finished phrase.
  Stream<String> get phrases => _finals.stream;

  /// Fires when the recognizer stops, after a phrase, an error or a cancel.
  Stream<void> get ends => _ends.stream;

  Future<T?> _call<T>(String method, [Map<String, Object?>? args]) async {
    try {
      return await _control.invokeMethod<T>(method, args);
    } on PlatformException catch (e) {
      debugPrint('voice $method failed: $e');
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  Future<bool> available() async => (await _call<bool>('voiceAvailable')) ?? false;
  Future<bool> hasMic() async => (await _call<bool>('hasMic')) ?? false;
  Future<bool> requestMic() async => (await _call<bool>('requestMic')) ?? false;

  /// [language] is a BCP 47 tag like en-IN, or empty for the phone's language.
  Future<bool> start(String language) async {
    error = null;
    errorCode = null;
    partial = '';
    listening = true;
    notifyListeners();
    final ok = (await _call<bool>('voiceStart', {'language': language})) ?? false;
    if (!ok) {
      listening = false;
      notifyListeners();
    }
    return ok;
  }

  Future<void> stop() => _call('voiceStop');

  Future<void> cancel() async {
    await _call('voiceCancel');
    listening = false;
    partial = '';
    level = 0;
    notifyListeners();
  }

  /// Errors that just mean "heard nothing", which continuous listening can ignore.
  static bool isSilence(int? code) => code == 6 || code == 7; // SPEECH_TIMEOUT, NO_MATCH

  void _onEvent(Object? e) {
    if (e is! Map) return;
    switch (e['type']) {
      case 'ready':
      case 'begin':
        listening = true;
      case 'level':
        final db = (e['db'] as num?)?.toDouble() ?? 0;
        level = ((db + 2) / 12).clamp(0.0, 1.0);
      case 'partial':
        partial = (e['text'] as String?) ?? '';
      case 'final':
        final text = (e['text'] as String?) ?? '';
        partial = '';
        if (text.trim().isNotEmpty) _finals.add(text);
      case 'error':
        errorCode = e['code'] as int?;
        error = e['message'] as String?;
      case 'end':
        listening = false;
        level = 0;
        partial = '';
        _ends.add(null);
    }
    notifyListeners();
  }
}
