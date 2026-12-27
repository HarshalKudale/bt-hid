import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A saved piece of text, such as a URL, an address or a command.
@immutable
class Snippet {
  const Snippet({required this.id, required this.title, required this.text, this.enterAfter = false});

  factory Snippet.fromJson(Map<String, Object?> m) => Snippet(
    id: (m['id'] as String?) ?? '',
    title: (m['title'] as String?) ?? '',
    text: (m['text'] as String?) ?? '',
    enterAfter: m['enterAfter'] == true,
  );

  final String id;
  final String title;
  final String text;

  /// Press Enter once the text is typed (to open a URL or run a command).
  final bool enterAfter;

  /// The title, or the first line of the text when there is no title.
  String get label {
    if (title.trim().isNotEmpty) return title.trim();
    final first = text.trim().split('\n').first;
    return first.length > 60 ? '${first.substring(0, 60)}…' : first;
  }

  /// What actually gets typed.
  String get typed => enterAfter ? '$text\n' : text;

  bool get looksLikeUrl => RegExp(r'^(https?://|www\.)\S+$').hasMatch(text.trim());

  Snippet copyWith({String? title, String? text, bool? enterAfter}) => Snippet(
    id: id,
    title: title ?? this.title,
    text: text ?? this.text,
    enterAfter: enterAfter ?? this.enterAfter,
  );

  Map<String, Object?> toJson() => {'id': id, 'title': title, 'text': text, 'enterAfter': enterAfter};
}

/// Saved snippets, kept on the phone in order.
class SnippetStore extends ChangeNotifier {
  SnippetStore._();
  static final SnippetStore instance = SnippetStore._();

  static const _key = 'snippets';

  List<Snippet> _items = const [];
  List<Snippet> get items => _items;
  bool _loaded = false;

  static String encode(List<Snippet> list) => jsonEncode([for (final s in list) s.toJson()]);

  static List<Snippet> decode(String? raw) {
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw);
      if (list is! List) return const [];
      return [
        for (final e in list)
          if (e is Map) Snippet.fromJson(e.cast<String, Object?>()),
      ];
    } catch (_) {
      return const [];
    }
  }

  Future<void> load() async {
    if (_loaded) return;
    final p = await SharedPreferences.getInstance();
    _items = decode(p.getString(_key));
    _loaded = true;
    notifyListeners();
  }

  Future<void> _save() async {
    notifyListeners();
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, encode(_items));
  }

  String newId() => DateTime.now().microsecondsSinceEpoch.toRadixString(36);

  Future<void> upsert(Snippet s) {
    final i = _items.indexWhere((e) => e.id == s.id);
    _items = [..._items];
    if (i >= 0) {
      _items[i] = s;
    } else {
      _items.add(s);
    }
    return _save();
  }

  Future<void> remove(String id) {
    _items = _items.where((e) => e.id != id).toList();
    return _save();
  }

  /// Restores a snippet removed by mistake at its old place.
  Future<void> insertAt(int index, Snippet s) {
    _items = [..._items]..insert(index.clamp(0, _items.length), s);
    return _save();
  }

  /// Moves the snippet at [from] so it ends up at index [to].
  Future<void> move(int from, int to) {
    final list = [..._items];
    final s = list.removeAt(from);
    list.insert(to.clamp(0, list.length), s);
    _items = list;
    return _save();
  }
}
