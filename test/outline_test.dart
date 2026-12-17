import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/services/outline_service.dart';

void main() {
  group('extractOutline', () {
    test('mendeteksi heading Markdown beserta levelnya', () {
      const text = '# Judul\n\nTeks biasa\n\n## Bagian **satu**\n';
      final symbols = extractOutline(languageId: 'markdown', text: text);

      expect(symbols.map((symbol) => symbol.label), ['Judul', 'Bagian satu']);
      expect(symbols[0].depth, 0);
      expect(symbols[1].depth, 1);
      expect(symbols[1].line, 5);
      expect(text.substring(symbols[1].offset), startsWith('## Bagian'));
    });

    test('mendeteksi class dan fungsi Python dengan indentasi', () {
      const text =
          'class A:\n    def satu(self):\n        pass\n\ndef dua():\n    pass\n';
      final symbols = extractOutline(languageId: 'python', text: text);

      expect(symbols.map((symbol) => symbol.label), ['A', 'satu', 'dua']);
      expect(symbols[0].kind, OutlineKind.classType);
      expect(symbols[1].kind, OutlineKind.function);
      expect(symbols[1].depth, 1);
      expect(symbols[2].depth, 0);
    });

    test('mendeteksi class dan metode Dart', () {
      const text = 'class Foo {\n'
          '  void bar() {\n'
          '  }\n'
          '\n'
          '  int get nilai => 1;\n'
          '}\n'
          '\n'
          'void main() {}\n';
      final symbols = extractOutline(languageId: 'dart', text: text);

      expect(
        symbols.map((symbol) => symbol.label),
        containsAll(<String>['Foo', 'bar', 'nilai', 'main']),
      );
      expect(symbols.firstWhere((s) => s.label == 'Foo').kind,
          OutlineKind.classType);
      expect(symbols.firstWhere((s) => s.label == 'bar').depth, 1);
    });

    test('mendeteksi id dan heading HTML', () {
      const text = '<body><section id="hero"><h2>Halo</h2></section></body>';
      final symbols = extractOutline(languageId: 'html', text: text);

      expect(symbols.map((symbol) => symbol.label), contains('#hero'));
      expect(symbols.map((symbol) => symbol.label), contains('Halo'));
      expect(symbols.firstWhere((s) => s.label == 'Halo').depth, 1);
    });

    test('mendeteksi selector dan at-rule CSS', () {
      const text = 'body {\n'
          '  color: red;\n'
          '}\n'
          '@media (max-width: 600px) {\n'
          '  .card {\n'
          '    padding: 8px;\n'
          '  }\n'
          '}\n';
      final symbols = extractOutline(languageId: 'css', text: text);

      final labels = symbols.map((symbol) => symbol.label).toList();
      expect(labels, contains('body'));
      expect(labels, contains('.card'));
      expect(labels.any((label) => label.startsWith('@media')), isTrue);
      expect(symbols.firstWhere((s) => s.label == '.card').depth, 1);
    });

    test('mendeteksi komponen JSX dan pemakaiannya', () {
      const text = 'export default function App() {\n'
          '  return (\n'
          '    <main>\n'
          '      <Header />\n'
          '      <ItemCard title="x" />\n'
          '    </main>\n'
          '  );\n'
          '}\n'
          'const Footer = () => <footer />;\n'
          'const MemoView = memo(function MemoView() { return null; });\n';
      final symbols = extractOutline(languageId: 'jsx', text: text);
      final labels = symbols.map((symbol) => symbol.label).toList();

      expect(
        labels,
        containsAll(<String>[
          'App',
          'Footer',
          'MemoView',
          '<Header>',
          '<ItemCard>',
        ]),
      );
      expect(
        symbols.firstWhere((symbol) => symbol.label == '<ItemCard>').kind,
        OutlineKind.element,
      );
      expect(
        symbols.firstWhere((symbol) => symbol.label == '<ItemCard>').detail,
        'Komponen JSX',
      );
      expect(
        symbols.firstWhere((symbol) => symbol.label == 'Footer').kind,
        OutlineKind.function,
      );
    });

    test('dokumen kosong tidak menghasilkan simbol', () {
      expect(extractOutline(languageId: 'dart', text: '   '), isEmpty);
    });
  });
}
