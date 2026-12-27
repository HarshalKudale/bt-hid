import 'dart:async';

import 'package:flutter/widgets.dart';

import '../hid/hid.dart';
import 'gestures.dart';

/// Streams finger positions to the host as a real multi-touch touchpad, so the
/// host's own pointer, tapping, scrolling and 3/4-finger gestures take over.
class NativeTouch {
  NativeTouch._();
  static final NativeTouch instance = NativeTouch._();

  static const _maxContacts = 5;
  static const _frameInterval = Duration(milliseconds: 8);

  final _contacts = <int, _Contact>{}; // pointer -> contact, in touch order
  bool _button = false;
  DateTime _lastSent = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _pending;

  bool get active => _contacts.isNotEmpty;

  void down(int pointer, Offset p) {
    if (_contacts.length >= _maxContacts) return;
    final used = _contacts.values.map((c) => c.id).toSet();
    var id = 0;
    while (used.contains(id)) {
      id++;
    }
    _contacts[pointer] = _Contact(id, toTouchUnits(p.dx), toTouchUnits(p.dy));
    _send();
  }

  void move(int pointer, Offset p) {
    final c = _contacts[pointer];
    if (c == null) return;
    c
      ..x = toTouchUnits(p.dx)
      ..y = toTouchUnits(p.dy);
    _schedule();
  }

  void up(int pointer) {
    final c = _contacts[pointer];
    if (c == null) return;
    // Report the lift at the last position with the tip cleared, then drop it.
    c.tip = false;
    _send();
    _contacts.remove(pointer);
  }

  void setButton(bool down) {
    _button = down;
    _send();
  }

  /// Lifts every finger, for when the page goes away mid-touch.
  void reset() {
    if (_contacts.isEmpty && !_button) return;
    for (final c in _contacts.values) {
      c.tip = false;
    }
    _button = false;
    _send();
    _contacts.clear();
  }

  void _schedule() {
    if (_pending != null) return;
    final wait = _frameInterval - DateTime.now().difference(_lastSent);
    if (wait <= Duration.zero) {
      _send();
    } else {
      _pending = Timer(wait, _send);
    }
  }

  void _send() {
    _pending?.cancel();
    _pending = null;
    _lastSent = DateTime.now();
    final flat = <int>[
      for (final c in _contacts.values) ...[c.id, c.tip ? 1 : 0, c.x, c.y],
    ];
    Hid.instance.touch(flat, button: _button);
  }
}

class _Contact {
  _Contact(this.id, this.x, this.y);
  final int id;
  int x;
  int y;
  bool tip = true;
}
