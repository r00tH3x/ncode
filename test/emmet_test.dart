import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/autocomplete/emmet.dart';
import 'package:ncode/autocomplete/engine.dart';

void main() {
  group('EmmetExpander', () {
    test('! menghasilkan boilerplate HTML5 dengan marker kursor', () {
      final html = EmmetExpander.expand('!');
      expect(html, isNotNull);
      expect(html, contains('<!DOCTYPE html>'));
      expect(html, contains('<html'));
      expect(html, contains(r'$0'));
    });

    test('class dan id', () {
      expect(
        EmmetExpander.expand('div.container'),
        '<div class="container">\$0</div>',
      );
      expect(
        EmmetExpander.expand('a#home.link'),
        '<a id="home" class="link">\$0</a>',
      );
    });

    test('anak, saudara, dan pengulangan', () {
      final list = EmmetExpander.expand('ul>li*3');
      expect(list, isNotNull);
      expect('<li'.allMatches(list!).length, 3);

      final nested = EmmetExpander.expand('div>span+em');
      expect(nested, contains('<span>'));
      expect(nested, contains('<em>'));
    });

    test('teks dan alias input', () {
      expect(EmmetExpander.expand('p{Hello}'), '<p>Hello</p>\$0');
      final input = EmmetExpander.expand('input:text');
      expect(input, contains('type="text"'));
    });

    test('singkatan tidak valid mengembalikan null', () {
      expect(EmmetExpander.expand('div..'), isNull);
    });

    test('tag biasa tidak dianggap Emmet', () {
      expect(EmmetExpander.shouldOffer('div'), isFalse);
      expect(EmmetExpander.shouldOffer('div.'), isFalse);
      expect(EmmetExpander.shouldOffer('div.container'), isTrue);
      expect(EmmetExpander.shouldOffer('!'), isTrue);
    });
  });

  group('AutocompleteEngine.abbreviationAt', () {
    const engine = AutocompleteEngine();

    test('mengambil singkatan utuh', () {
      expect(engine.abbreviationAt('!', 1), '!');
      expect(
        engine.abbreviationAt('  div.container', 15),
        'div.container',
      );
      expect(engine.abbreviationAt('ul>li*3', 7), 'ul>li*3');
    });

    test('tidak memicu di dalam tag', () {
      expect(engine.abbreviationAt('<div', 4), '');
    });

    test('mendeteksi blok style/script', () {
      const html = '<style>div.foo</style>\n<div class="x"></div>';
      expect(engine.inHtmlRawText(html, 12), isTrue);
      expect(engine.inHtmlRawText(html, html.length), isFalse);
    });

    test('kata dengan tanda seru bukan Emmet', () {
      expect(engine.abbreviationAt('Hello!', 6), 'Hello!');
      expect(EmmetExpander.shouldOffer('Hello!'), isFalse);
    });
  });
}
