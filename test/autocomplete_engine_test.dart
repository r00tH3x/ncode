import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/autocomplete/engine.dart';
import 'package:ncode/autocomplete/models.dart';
import 'package:ncode/autocomplete/specs.dart';

void main() {
  const engine = AutocompleteEngine();

  test('prefixAt mengambil kata tepat sebelum kursor', () {
    expect(engine.prefixAt('const foo = ba', 14), 'ba');
    expect(engine.prefixAt('abc', 0), '');
    expect(engine.prefixAt('1234', 4), '1234');
  });

  test('HTML menyarankan tag div untuk prefix "di"', () {
    final items = engine.suggest(
      text: '<di',
      cursor: 3,
      spec: htmlSpec,
      languageId: 'html',
    );
    expect(items.any((item) => item.label == 'div'), isTrue);
  });

  test('Snippet HTML lengkap terpilih untuk prefix "div"', () {
    final items = engine.suggest(
      text: '<div',
      cursor: 4,
      spec: htmlSpec,
      languageId: 'html',
    );
    expect(items.first.label, 'div');
    expect(items.first.insertText.contains('</div>'), isTrue);
  });

  test('CSS menyarankan properti display', () {
    final items = engine.suggest(
      text: 'dis',
      cursor: 3,
      spec: cssSpec,
      languageId: 'css',
    );
    expect(items.any((item) => item.label == 'display'), isTrue);
  });

  test('JS menyarankan snippet console.log', () {
    final items = engine.suggest(
      text: 'lo',
      cursor: 2,
      spec: jsSpec,
      languageId: 'js',
    );
    expect(items.first.label, 'log');
  });

  test('JS tidak memunculkan saran untuk satu huruf', () {
    final items = engine.suggest(
      text: 'l',
      cursor: 1,
      spec: jsSpec,
      languageId: 'js',
    );
    expect(items, isEmpty);
  });

  test('Simbol dari dokumen ikut disarankan', () {
    final items = engine.suggest(
      text: 'const nilaiPanjang = 1;\nni',
      cursor: 26,
      spec: jsSpec,
      languageId: 'js',
    );
    expect(items.any((item) => item.label == 'nilaiPanjang'), isTrue);
  });

  test('Snippet HTML tidak menghasilkan tag ganda saat mengetik "<div"', () {
    const text = '<div';
    final items = engine.suggest(
      text: text,
      cursor: text.length,
      spec: htmlSpec,
      languageId: 'html',
    );
    final item = items.firstWhere((entry) => entry.label == 'div');
    final start = engine.prefixStart(text, text.length);
    final insert = engine.contextualInsert(
      text: text,
      prefixStart: start,
      item: item,
    );
    final result = text.replaceRange(start, text.length, insert);

    expect(start, 1);
    expect(result.startsWith('<div>'), isTrue);
    expect(result.contains('<<'), isFalse);
  });

  test('Snippet HTML tetap membuka tag saat diketik tanpa "<"', () {
    const text = 'div';
    final items = engine.suggest(
      text: text,
      cursor: text.length,
      spec: htmlSpec,
      languageId: 'html',
    );
    final item = items.firstWhere((entry) => entry.label == 'div');
    final start = engine.prefixStart(text, text.length);
    final insert = engine.contextualInsert(
      text: text,
      prefixStart: start,
      item: item,
    );

    expect(insert.startsWith('<div>'), isTrue);
  });

  test('console.lo tidak menghasilkan console.console.log', () {
    const text = 'console.lo';
    final items = engine.suggest(
      text: text,
      cursor: text.length,
      spec: jsSpec,
      languageId: 'js',
    );
    final item = items.firstWhere((entry) => entry.label == 'log');
    final start = engine.prefixStart(text, text.length);
    final insert = engine
        .contextualInsert(
          text: text,
          prefixStart: start,
          item: item,
        )
        .replaceAll(kCursorMarker, '');
    final result = text.replaceRange(start, text.length, insert);

    expect(result, 'console.log();');
  });

  test('Snippet CSS tidak muncul saat mengetik selector .kelas', () {
    final items = engine.suggest(
      text: '.flex-c',
      cursor: 7,
      spec: cssSpec,
      languageId: 'css',
    );
    expect(items.any((item) => item.label == 'flex-center'), isFalse);
  });

  test('Snippet @media tidak menghasilkan "@@"', () {
    const text = '@med';
    final items = engine.suggest(
      text: text,
      cursor: text.length,
      spec: cssSpec,
      languageId: 'css',
    );
    final item = items.firstWhere((entry) => entry.label == 'media');
    final start = engine.prefixStart(text, text.length);
    final insert = engine.contextualInsert(
      text: text,
      prefixStart: start,
      item: item,
    );

    expect(start, 1);
    expect(insert.startsWith('@'), isFalse);
  });

  test('JSX menyarankan tag div beserta snippet penutup', () {
    final items = engine.suggest(
      text: '<di',
      cursor: 3,
      spec: jsxSpec,
      languageId: 'jsx',
    );
    final item = items.firstWhere((entry) => entry.label == 'div');
    expect(item.insertText, contains('</div>'));
  });

  test('JSX menyarankan atribut className di dalam tag', () {
    final items = engine.suggest(
      text: '<div cla',
      cursor: 8,
      spec: jsxSpec,
      languageId: 'jsx',
    );
    expect(
      items.any(
        (entry) =>
            entry.label == 'className' &&
            entry.kind == CompletionKind.attribute,
      ),
      isTrue,
    );
    expect(items.any((entry) => entry.label == 'div'), isFalse);
  });

  test('TSX menyarankan atribut onClick dan snippet hook', () {
    final attributeItems = engine.suggest(
      text: '<button onCli',
      cursor: 13,
      spec: tsxSpec,
      languageId: 'tsx',
    );
    expect(attributeItems.any((entry) => entry.label == 'onClick'), isTrue);

    final hookItems = engine.suggest(
      text: 'useSt',
      cursor: 5,
      spec: tsxSpec,
      languageId: 'tsx',
    );
    expect(
      hookItems.any(
        (entry) =>
            entry.label == 'useState' && entry.kind == CompletionKind.snippet,
      ),
      isTrue,
    );
  });

  test('autocomplete JSX tidak menyarankan tag saat kurung tag sudah tutup',
      () {
    const text = '<div></div> hea';
    final items = engine.suggest(
      text: text,
      cursor: text.length,
      spec: jsxSpec,
      languageId: 'jsx',
    );
    expect(items.any((entry) => entry.label == 'header'), isFalse);

    const inside = '<hea';
    final insideItems = engine.suggest(
      text: inside,
      cursor: inside.length,
      spec: jsxSpec,
      languageId: 'jsx',
    );
    expect(insideItems.any((entry) => entry.label == 'header'), isTrue);
  });
}
