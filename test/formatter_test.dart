import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/formatter.dart';

void main() {
  group('formatDocument', () {
    test('merapikan JSON dengan indentasi dua spasi', () {
      final result = formatDocument(
        languageId: 'json',
        text: '{"name":"Ncode","tags":["editor","offline"]}',
      );

      expect(result.ok, isTrue);
      expect(
        result.text,
        '{\n'
        '  "name": "Ncode",\n'
        '  "tags": [\n'
        '    "editor",\n'
        '    "offline"\n'
        '  ]\n'
        '}',
      );
    });

    test('menolak JSON yang tidak valid', () {
      final result = formatDocument(
        languageId: 'json',
        text: '{"name": }',
      );

      expect(result.ok, isFalse);
      expect(result.error, contains('JSON tidak valid'));
    });

    test('memecah CSS satu baris dan menata indentasi', () {
      final result = formatDocument(
        languageId: 'css',
        text: 'body{color:red;background:#fff}'
            '@media (max-width:600px){.card{padding:8px}}',
      );

      expect(result.ok, isTrue);
      expect(
        result.text,
        'body {\n'
        '  color:red;\n'
        '  background:#fff\n'
        '}\n'
        '@media (max-width:600px) {\n'
        '  .card {\n'
        '    padding:8px\n'
        '  }\n'
        '}',
      );
    });

    test('tidak memecah titik koma di dalam string atau url', () {
      final result = formatDocument(
        languageId: 'css',
        text:
            '.a{background:url("data:image/svg+xml;base64,abc;def");color:red}',
      );

      expect(result.ok, isTrue);
      expect(result.text, contains('url("data:image/svg+xml;base64,abc;def")'));
      expect(result.text, contains('  color:red'));
    });

    test('merapikan HTML dan mempertahankan tag inline', () {
      final result = formatDocument(
        languageId: 'html',
        text: '<div id="app"><h1>Judul</h1>'
            '<p>Halo <b>dunia</b>!</p><ul><li>Satu</li></ul></div>',
      );

      expect(result.ok, isTrue);
      expect(result.text, contains('<div id="app">'));
      expect(result.text, contains('  <h1>Judul</h1>'));
      expect(result.text, contains('  <p>Halo <b>dunia</b>!</p>'));
      expect(result.text, contains('    <li>Satu</li>'));
    });

    test('isi pre tidak diubah', () {
      final result = formatDocument(
        languageId: 'html',
        text: '<div><pre>  satu\n dua</pre></div>',
      );

      expect(result.ok, isTrue);
      expect(result.text, contains('<pre>  satu\n dua</pre>'));
    });

    test('memberi pesan untuk bahasa yang belum didukung', () {
      final result = formatDocument(
        languageId: 'python',
        text: 'print("halo")',
      );

      expect(result.ok, isFalse);
      expect(result.error, contains('belum tersedia'));
      expect(supportsFormatting('python'), isFalse);
      expect(supportsFormatting('html'), isTrue);
    });

    test('dokumen kosong tetap aman', () {
      expect(formatDocument(languageId: 'html', text: '   ').text, '');
      expect(formatDocument(languageId: 'css', text: '').text, '');
    });
  });
}
