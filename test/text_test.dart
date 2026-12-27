import 'package:bthid/text/snippets.dart';
import 'package:bthid/text/typing.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('typing helpers', () {
    test('swaps curly quotes, dashes and odd spaces', () {
      expect(normalizeForTyping('It\u2019s \u201Cfine\u201D \u2014 ok\u2026'), 'It\'s "fine" - ok...');
      expect(normalizeForTyping('a\u00A0b\r\nc\rd'), 'a b\nc\nd');
    });

    test('every printable ASCII character, tab and new line can be typed', () {
      for (var c = 0x20; c <= 0x7E; c++) {
        expect(canType(String.fromCharCode(c)), isTrue, reason: 'code $c');
      }
      expect(canType('\n'), isTrue);
      expect(canType('\t'), isTrue);
      expect(canType('é'), isFalse);
      expect(canType('₹'), isFalse);
    });

    test('lists untypable characters once each', () {
      expect(untypable('café ₹5 é 😀'), ['é', '₹', '😀']);
      expect(untypableNote('https://example.com/?q=1#x'), isNull);
      expect(untypableNote('naïve'), contains('ï'));
    });

    test('joins spoken phrases with one space', () {
      expect(joinPhrase('', 'hello'), 'hello');
      expect(joinPhrase('hello', ' world '), 'hello world');
      expect(joinPhrase('hello\n', 'world'), 'hello\nworld');
      expect(joinPhrase('hello', '  '), 'hello');
    });

    test('typing speeds keep the fast default', () {
      expect(TypingSpeed.byName(null), TypingSpeed.normal);
      expect(TypingSpeed.normal.intervalMs, 24);
      expect(TypingSpeed.byName('slow'), TypingSpeed.slow);
    });
  });

  group('snippets', () {
    test('round trip through storage', () {
      const list = [
        Snippet(id: 'a', title: 'Docs', text: 'https://flutter.dev', enterAfter: true),
        Snippet(id: 'b', title: '', text: 'first line\nsecond'),
      ];
      final back = SnippetStore.decode(SnippetStore.encode(list));
      expect(back.length, 2);
      expect(back[0].typed, 'https://flutter.dev\n');
      expect(back[0].looksLikeUrl, isTrue);
      expect(back[1].label, 'first line');
      expect(back[1].typed, 'first line\nsecond');
    });

    test('bad stored data gives an empty list', () {
      expect(SnippetStore.decode('not json'), isEmpty);
      expect(SnippetStore.decode('{"a":1}'), isEmpty);
      expect(SnippetStore.decode(null), isEmpty);
    });
  });
}
