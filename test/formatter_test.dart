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

    test('merapikan JavaScript: indentasi, else, dan titik koma', () {
      final result = formatDocument(
        languageId: 'js',
        text: 'function hello(name){if(name){console.log("hi "+name);}'
            'else{console.log("no");}}',
      );

      expect(result.ok, isTrue);
      expect(
        result.text,
        'function hello(name) {\n'
        '  if(name) {\n'
        '    console.log("hi "+name);\n'
        '  } else {\n'
        '    console.log("no");\n'
        '  }\n'
        '}',
      );
    });

    test('tidak memecah titik koma di header for', () {
      final result = formatDocument(
        languageId: 'js',
        text: 'for(let i=0;i<3;i++){console.log(i);}',
      );

      expect(result.ok, isTrue);
      expect(result.text, contains('for(let i = 0; i<3; i++) {'));
    });

    test('menjaga isi string, komentar, template, dan regex', () {
      final result = formatDocument(
        languageId: 'js',
        text: r'const re=/a{2}\/b/g;const s=`x${y}`;'
            'const t="a;{b}";// komentar ; }\n/* blok { } */',
      );

      expect(result.ok, isTrue);
      expect(result.text, contains(r'const re = /a{2}\/b/g;'));
      expect(result.text, contains(r'const s = `x${y}`;'));
      expect(result.text, contains('const t = "a;{b}";'));
      expect(result.text, contains('// komentar ; }'));
      expect(result.text, contains('/* blok { } */'));
    });

    test('merapikan TypeScript dan spasi operator ??', () {
      final result = formatDocument(
        languageId: 'ts',
        text: 'interface User<T>{name:string;age:number;}'
            'const n=a??b;const m=a??=3;',
      );

      expect(result.ok, isTrue);
      expect(
        result.text,
        contains(
          'interface User<T> {\n'
          '  name: string;\n'
          '  age: number;\n'
          '}',
        ),
      );
      expect(result.text, contains('const n = a ?? b;'));
      expect(result.text, contains('const m = a ??= 3;'));
    });

    test('merapikan JSX dan TSX tanpa merusak tag atau ekspresi', () {
      final jsx = formatDocument(
        languageId: 'jsx',
        text: 'const el=<div className="app">Halo {name}</div>;',
      );
      expect(jsx.ok, isTrue);
      expect(jsx.text, 'const el = <div className="app">Halo {name}</div>;');

      final tsx = formatDocument(
        languageId: 'tsx',
        text: 'const el: JSX.Element=<MyComp value={1} />;',
      );
      expect(tsx.ok, isTrue);
      expect(tsx.text, 'const el: JSX.Element = <MyComp value={1} />;');

      final legacyJs = formatDocument(
        languageId: 'js',
        text: 'const el=<div>Halo {name}</div>;',
      );
      expect(legacyJs.ok, isTrue);
      expect(legacyJs.text, 'const el = <div>Halo {name}</div>;');

      expect(supportsFormatting('js'), isTrue);
      expect(supportsFormatting('ts'), isTrue);
      expect(supportsFormatting('jsx'), isTrue);
      expect(supportsFormatting('tsx'), isTrue);
    });

    test('menjaga teks dan indentasi JSX multi-baris', () {
      final result = formatDocument(
        languageId: 'jsx',
        text: 'function App(){\n'
            'return (\n'
            '<div className="app">\n'
            "<span title='x'>Halo {name}</span>\n"
            '<MyComp value={1} items={[1, 2]} />\n'
            '</div>\n'
            ');\n'
            '}',
      );

      expect(result.ok, isTrue);
      expect(result.text, contains('<div className="app">'));
      expect(result.text, contains("<span title='x'>Halo {name}</span>"));
      expect(result.text, contains('<MyComp value={1} items={[1, 2]} />'));
      expect(result.text, contains('  return ('));
      expect(result.text, contains('    <span'));
      expect(result.text, contains('  </div>'));

      final again = formatDocument(
        languageId: 'jsx',
        text: result.text!,
      );
      expect(again.ok, isTrue);
      expect(again.text, result.text);
    });

    test('fragment dan ekspresi bersyarat JSX tetap utuh', () {
      final result = formatDocument(
        languageId: 'tsx',
        text: 'const x=a?<>{items.map(i=><span key={i}/>)}</>:'
            '<p>kosong</p>;',
      );

      expect(result.ok, isTrue);
      expect(result.text, contains('<>'));
      expect(result.text, contains('</>'));
      expect(result.text, contains('<span key={i}/>'));
      expect(result.text, contains('<p>kosong</p>'));
    });

    test('tidak menganggap operator perbandingan sebagai JSX', () {
      final result = formatDocument(
        languageId: 'js',
        text: 'const x=a<b?a:b;',
      );

      expect(result.ok, isTrue);
      expect(result.text, contains('a<b'));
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
