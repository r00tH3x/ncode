import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/autocomplete/engine.dart';
import 'package:ncode/autocomplete/models.dart';
import 'package:ncode/autocomplete/specs.dart';
import 'package:ncode/core/project_index.dart';

ProjectIndex _project() {
  final files = <FileIndex>[
    indexSourceFile(
      path: 'src/utils.ts',
      languageId: 'ts',
      text: '''
export function hitungTotal(items: number[]) {
  return items.length;
}
export const API_URL = 'https://contoh.test';
export default function utama() {
  return hitungTotal([]);
}
''',
    ),
    indexSourceFile(
      path: 'src/user.ts',
      languageId: 'ts',
      text: '''
export class User {
  constructor(public name: string) {}
  sapa() {
    return 'hai ' + this.name;
  }
  gantiNama(nama: string) {
    this.name = nama;
  }
}
''',
    ),
    indexSourceFile(
      path: 'src/api.ts',
      languageId: 'ts',
      text: '''
export const ambilData = () => fetch('/data');
export function simpan(data: unknown) {
  return data;
}
''',
    ),
    indexSourceFile(
      path: 'styles.css',
      languageId: 'css',
      text: '''
.card { color: red; }
.card-title { font-weight: 700; }
#header { padding: 8px; }
''',
    ),
    indexSourceFile(
      path: 'index.html',
      languageId: 'html',
      text: '<div class="kartu" id="utama"></div>',
    ),
  ];
  return ProjectIndex.fromFiles(
    files,
    paths: files.map((file) => file.path),
  );
}

void main() {
  const engine = AutocompleteEngine();
  final project = _project();

  test('import path menyarankan file relatif tanpa ekstensi TS', () {
    const text = "import { hitungTotal } from './ut";
    final items = engine.suggest(
      text: text,
      cursor: text.length,
      spec: tsSpec,
      languageId: 'ts',
      index: project,
      filePath: 'src/app.ts',
    );
    expect(items, isNotEmpty);
    expect(items.first.label, './utils');
    expect(items.first.kind, CompletionKind.file);
    expect(items.first.replaceStart, text.indexOf("'./") + 1);
  });

  test('import path bekerja walau prefix kosong setelah kutip', () {
    const text = "import x from '";
    final items = engine.suggest(
      text: text,
      cursor: text.length,
      spec: jsSpec,
      languageId: 'js',
      index: project,
      filePath: 'src/app.js',
    );
    expect(items, isNotEmpty);
    expect(items.any((item) => item.label == './utils.ts'), isTrue);
    expect(items.any((item) => item.label == './user.ts'), isTrue);
  });

  test('selector CSS menyarankan class dari proyek bahkan prefix kosong', () {
    final items = engine.suggest(
      text: '.',
      cursor: 1,
      spec: cssSpec,
      languageId: 'css',
      index: project,
    );
    expect(items.map((item) => item.label),
        containsAll(<String>['card', 'card-title', 'kartu']));
    expect(items.every((item) => item.kind == CompletionKind.selector), isTrue);

    final filtered = engine.suggest(
      text: '.card-t',
      cursor: 7,
      spec: cssSpec,
      languageId: 'css',
      index: project,
    );
    expect(filtered.first.label, 'card-title');
  });

  test('id CSS menyarankan id dari proyek', () {
    final items = engine.suggest(
      text: 'body #he',
      cursor: 8,
      spec: cssSpec,
      languageId: 'css',
      index: project,
    );
    expect(items.first.label, 'header');
    expect(items.first.replaceStart, 6);
  });

  test('atribut class HTML dan JSX menyarankan class CSS', () {
    final html = engine.suggest(
      text: '<div class="ca',
      cursor: 14,
      spec: htmlSpec,
      languageId: 'html',
      index: project,
      filePath: 'index.html',
    );
    expect(html.any((item) => item.label == 'card'), isTrue);
    expect(html.first.replaceStart, 12);

    final jsx = engine.suggest(
      text: '<div className="ka',
      cursor: 19,
      spec: tsxSpec,
      languageId: 'tsx',
      index: project,
      filePath: 'src/App.tsx',
    );
    expect(jsx.first.label, 'kartu');
  });

  test('atribut id HTML menyarankan id CSS', () {
    final items = engine.suggest(
      text: '<div id="ut',
      cursor: 12,
      spec: htmlSpec,
      languageId: 'html',
      index: project,
      filePath: 'index.html',
    );
    expect(items.first.label, 'utama');
  });

  test('member dari class lokal dan variabel bertipe', () {
    const text = '''
class User {
  sapa() { return 'hai'; }
  gantiNama(nama) {}
}
const user = new User();
user.sa
''';
    final items = engine.suggest(
      text: text,
      cursor: text.trimRight().length,
      spec: tsSpec,
      languageId: 'ts',
      index: project,
      filePath: 'src/lokal.ts',
    );
    expect(items.first.label, 'sapa');
    expect(items.any((item) => item.label == 'gantiNama'), isFalse);
  });

  test('member dari import class lintas file', () {
    const text = '''
import { User } from './user';
const u = new User('A');
u.
''';
    final items = engine.suggest(
      text: text,
      cursor: text.length,
      spec: tsSpec,
      languageId: 'ts',
      index: project,
      filePath: 'src/app.ts',
    );
    expect(items.map((item) => item.label),
        containsAll(<String>['sapa', 'gantiNama']));
    expect(items.first.detail, 'src/user.ts:3');
  });

  test('member dari import namespace', () {
    const text = "import * as api from './api';\napi.a";
    final items = engine.suggest(
      text: text,
      cursor: text.length,
      spec: tsSpec,
      languageId: 'ts',
      index: project,
      filePath: 'src/app.ts',
    );
    expect(items.first.label, 'ambilData');
  });

  test('member bawaan console dengan snippet tetap berfungsi', () {
    const text = 'console.lo';
    final items = engine.suggest(
      text: text,
      cursor: text.length,
      spec: jsSpec,
      languageId: 'js',
      index: project,
      filePath: 'src/app.js',
    );
    final log = items.firstWhere((item) => item.label == 'log');
    final start = engine.prefixStart(text, text.length);
    final insert = engine
        .contextualInsert(
          text: text,
          prefixStart: start,
          item: log,
        )
        .replaceAll(r'$0', '');
    expect(text.replaceRange(start, text.length, insert), 'console.log();');
  });

  test('member tak dikenal kembali ke saran kata dokumen', () {
    const text = 'const background = 1;\nhalo.ba';
    final items = engine.suggest(
      text: text,
      cursor: text.length,
      spec: jsSpec,
      languageId: 'js',
      index: project,
      filePath: 'src/app.js',
    );
    expect(items.any((item) => item.label == 'background'), isTrue);
  });

  test('simbol lintas file muncul dengan detail path dan baris', () {
    const text = 'hit';
    final items = engine.suggest(
      text: text,
      cursor: text.length,
      spec: tsSpec,
      languageId: 'ts',
      index: project,
      filePath: 'src/app.ts',
    );
    final item = items.firstWhere((item) => item.label == 'hitungTotal');
    expect(item.kind, CompletionKind.symbol);
    expect(item.detail, 'src/utils.ts:1');
  });
}
