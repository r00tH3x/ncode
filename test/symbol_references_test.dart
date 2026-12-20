import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/project_index.dart';
import 'package:ncode/core/symbol_references.dart';

void main() {
  test('mencari referensi identifier lintas file tanpa komentar/string', () {
    const utils = '''
export function hitungTotal(items) {
  // hitungTotal di komentar
  return 'hitungTotal' + items.length;
}
''';
    const app = '''
import { hitungTotal } from './utils';
const total = hitungTotal([]);
console.log(hitungTotal);
''';
    final index = ProjectIndex.fromFiles(
      <FileIndex>[
        indexSourceFile(
          path: 'src/utils.js',
          languageId: 'js',
          text: utils,
        ),
        indexSourceFile(
          path: 'src/app.js',
          languageId: 'js',
          text: app,
        ),
      ],
      paths: <String>['src/utils.js', 'src/app.js'],
    );
    final result = findSymbolReferences(
      index: index,
      languageId: 'js',
      text: app,
      cursor: app.indexOf('hitungTotal([])') + 2,
      currentPath: 'src/app.js',
    );
    expect(result, isNotNull);
    expect(result!.target.name, 'hitungTotal');
    expect(result.target.kind, ReferenceTargetKind.identifier);
    expect(result.references, hasLength(4));
    final paths = result.references.map((ref) => ref.path).toSet();
    expect(paths, <String>{'src/utils.js', 'src/app.js'});

    final declaration =
        result.references.firstWhere((ref) => ref.path == 'src/utils.js');
    expect(declaration.isDeclaration, isTrue);
    expect(declaration.line, 1);

    // Referensi tidak boleh ikut mencocokkan identifier yang lebih panjang.
    const mixed = 'const hitungTotalLain = 1;\nconsole.log(hitungTotal);';
    final longer = findSymbolReferences(
      index: index,
      languageId: 'js',
      text: mixed,
      cursor: mixed.indexOf('hitungTotal)') + 2,
      currentPath: 'src/lain.js',
    );
    final local =
        longer!.references.where((ref) => ref.path == 'src/lain.js').toList();
    expect(local, hasLength(1));
    expect(local.single.offset, mixed.indexOf('hitungTotal)'));
  });

  test('memakai teks editor terbuka sebagai override indeks', () {
    final index = ProjectIndex.fromFiles(
      <FileIndex>[
        indexSourceFile(
          path: 'app.js',
          languageId: 'js',
          text: 'const nilai = 1;',
        ),
      ],
    );
    const edited =
        'const nilai = 1;\nconsole.log(nilai);\nconst salinan = nilai;';
    final result = findSymbolReferences(
      index: index,
      languageId: 'js',
      text: edited,
      cursor: edited.indexOf('nilai = 1') + 2,
      currentPath: 'app.js',
    );
    expect(result!.references, hasLength(3));
  });

  test('rename identifier di semua file dan memvalidasi nama', () {
    const utils = '''
export function hitungTotal(items) {
  return items.length;
}
''';
    const app = '''
import { hitungTotal } from './utils';
const total = hitungTotal([]);
''';
    final index = ProjectIndex.fromFiles(
      <FileIndex>[
        indexSourceFile(
          path: 'src/utils.js',
          languageId: 'js',
          text: utils,
        ),
        indexSourceFile(
          path: 'src/app.js',
          languageId: 'js',
          text: app,
        ),
      ],
      paths: <String>['src/utils.js', 'src/app.js'],
    );
    final plan = buildRenamePlan(
      index: index,
      languageId: 'js',
      text: app,
      cursor: app.indexOf('hitungTotal([])') + 2,
      currentPath: 'src/app.js',
      newName: 'jumlahkan',
    );
    expect(plan.target.name, 'hitungTotal');
    expect(plan.newName, 'jumlahkan');
    expect(plan.fileCount, 2);
    expect(plan.occurrenceCount, 3);
    expect(plan.updatedTexts['src/utils.js'], contains('function jumlahkan'));
    expect(plan.updatedTexts['src/app.js'], contains('import { jumlahkan }'));
    expect(plan.updatedTexts['src/app.js'], contains('jumlahkan([])'));

    expect(
      () => buildRenamePlan(
        index: index,
        languageId: 'js',
        text: app,
        cursor: app.indexOf('hitungTotal([])') + 2,
        currentPath: 'src/app.js',
        newName: 'class',
      ),
      throwsA(isA<SymbolRenameException>()),
    );
    expect(
      () => buildRenamePlan(
        index: index,
        languageId: 'js',
        text: app,
        cursor: app.indexOf('hitungTotal([])') + 2,
        currentPath: 'src/app.js',
        newName: 'total',
      ),
      throwsA(isA<SymbolRenameException>()),
    );
    expect(
      () => buildRenamePlan(
        index: index,
        languageId: 'js',
        text: app,
        cursor: app.indexOf('hitungTotal([])') + 2,
        currentPath: 'src/app.js',
        newName: 'hitungTotal',
      ),
      throwsA(isA<SymbolRenameException>()),
    );
  });

  test('referensi dan rename class/id CSS serta atribut HTML/JSX', () {
    const css = '''
.kartu {
  color: red;
}
#utama {
  padding: 8px;
}
''';
    const html = '''
<div id="utama" class="kartu besar">Halo</div>
''';
    const jsx = '''
export function Kartu() {
  return <div className="kartu" id="utama" />;
}
''';
    final index = ProjectIndex.fromFiles(
      <FileIndex>[
        indexSourceFile(path: 'styles.css', languageId: 'css', text: css),
        indexSourceFile(path: 'index.html', languageId: 'html', text: html),
        indexSourceFile(path: 'Kartu.jsx', languageId: 'jsx', text: jsx),
      ],
      paths: <String>['styles.css', 'index.html', 'Kartu.jsx'],
    );

    final classRefs = findSymbolReferences(
      index: index,
      languageId: 'html',
      text: html,
      cursor: html.indexOf('kartu') + 2,
      currentPath: 'index.html',
    );
    expect(classRefs!.target.kind, ReferenceTargetKind.cssClass);
    expect(classRefs.target.name, 'kartu');
    expect(classRefs.references, hasLength(3));
    expect(
      classRefs.references.where((ref) => ref.isDeclaration),
      hasLength(1),
    );

    final classPlan = buildRenamePlan(
      index: index,
      languageId: 'html',
      text: html,
      cursor: html.indexOf('kartu') + 2,
      currentPath: 'index.html',
      newName: 'kartu-baru',
    );
    expect(classPlan.updatedTexts['styles.css'], contains('.kartu-baru {'));
    expect(
      classPlan.updatedTexts['index.html'],
      contains('class="kartu-baru besar"'),
    );
    expect(
      classPlan.updatedTexts['Kartu.jsx'],
      contains('className="kartu-baru"'),
    );

    final idRefs = findSymbolReferences(
      index: index,
      languageId: 'css',
      text: css,
      cursor: css.indexOf('utama') + 2,
      currentPath: 'styles.css',
    );
    expect(idRefs!.target.kind, ReferenceTargetKind.cssId);
    expect(idRefs.references, hasLength(3));
    final idPlan = buildRenamePlan(
      index: index,
      languageId: 'css',
      text: css,
      cursor: css.indexOf('utama') + 2,
      currentPath: 'styles.css',
      newName: 'konten',
    );
    expect(idPlan.updatedTexts['styles.css'], contains('#konten {'));
    expect(idPlan.updatedTexts['index.html'], contains('id="konten"'));
    expect(idPlan.updatedTexts['Kartu.jsx'], contains('id="konten"'));
  });

  test('selector di dalam blok style HTML ikut terhitung', () {
    const html = '''
<style>
.panel { color: blue; }
</style>
<section class="panel"></section>
''';
    final index = ProjectIndex.fromFiles(
      <FileIndex>[
        indexSourceFile(path: 'index.html', languageId: 'html', text: html),
      ],
      paths: <String>['index.html'],
    );
    final plan = buildRenamePlan(
      index: index,
      languageId: 'html',
      text: html,
      cursor: html.indexOf('class="panel"') + 'class="pan'.length,
      currentPath: 'index.html',
      newName: 'kotak',
    );
    expect(plan.updatedTexts['index.html'], contains('.kotak {'));
    expect(plan.updatedTexts['index.html'], contains('class="kotak"'));
  });

  test('dokumen aktif di luar proyek memakai path semu', () {
    const text = 'const x = 1;\nconsole.log(x);';
    final index = ProjectIndex.empty();
    final plan = buildRenamePlan(
      index: index,
      languageId: 'js',
      text: text,
      cursor: 6,
      newName: 'nilai',
    );
    expect(plan.updatedTexts.keys, <String>[kCurrentFileReferencePath]);
    expect(
      plan.updatedTexts[kCurrentFileReferencePath],
      'const nilai = 1;\nconsole.log(nilai);',
    );
  });
}
