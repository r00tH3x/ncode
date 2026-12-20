import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/project_index.dart';

void main() {
  group('path helpers', () {
    test('normalisasi dan join path', () {
      expect(normalizeIndexPath(r'.\src\\app.ts'), 'src/app.ts');
      expect(indexDirectoryOf('src/components/Button.tsx'), 'src/components');
      expect(joinIndexPath('src/app.ts', '../utils'), 'utils');
      expect(joinIndexPath('src/app.ts', '../../luar'), isNull);
      expect(projectRelativePath('/tmp/proyek', '/tmp/proyek/src/a.ts'),
          'src/a.ts');
      expect(projectRelativePath('/tmp/proyek', '/tmp/lain/a.ts'), isNull);
    });

    test('semanticLanguageIdForPath mengenali ekstensi web', () {
      expect(semanticLanguageIdForPath('a.HTML'), 'html');
      expect(semanticLanguageIdForPath('a.scss'), 'scss');
      expect(semanticLanguageIdForPath('a.jsx'), 'jsx');
      expect(semanticLanguageIdForPath('a.tsx'), 'tsx');
      expect(semanticLanguageIdForPath('a.json'), isNull);
    });

    test('relativeImportSpecifier melepas .ts/.tsx di TypeScript', () {
      expect(
        relativeImportSpecifier(
          fromPath: 'src/app.ts',
          targetPath: 'src/utils.ts',
          languageId: 'ts',
        ),
        './utils',
      );
      expect(
        relativeImportSpecifier(
          fromPath: 'src/app.ts',
          targetPath: 'src/components/Card.tsx',
          languageId: 'ts',
        ),
        './components/Card',
      );
      expect(
        relativeImportSpecifier(
          fromPath: 'src/app.js',
          targetPath: 'src/utils.js',
          languageId: 'js',
        ),
        './utils.js',
      );
    });

    test('resolveImportSpecifier mendukung index dan tukar ekstensi TS', () {
      const paths = <String>[
        'src/app.ts',
        'src/utils.ts',
        'src/components/index.tsx',
      ];
      expect(
        resolveImportSpecifier(
          fromPath: 'src/app.ts',
          specifier: './utils',
          availablePaths: paths,
        ),
        'src/utils.ts',
      );
      expect(
        resolveImportSpecifier(
          fromPath: 'src/app.ts',
          specifier: './utils.js',
          availablePaths: paths,
        ),
        'src/utils.ts',
      );
      expect(
        resolveImportSpecifier(
          fromPath: 'src/app.ts',
          specifier: './components',
          availablePaths: paths,
        ),
        'src/components/index.tsx',
      );
      expect(
        resolveImportSpecifier(
          fromPath: 'src/app.ts',
          specifier: 'react',
          availablePaths: paths,
        ),
        isNull,
      );
    });
  });

  group('ekstraksi JS/TS', () {
    test('mengambil deklarasi, member class, object literal, dan tipe', () {
      const source = '''
export function hitungTotal(items) {
  return items.length;
}
export const API_URL = 'https://contoh.test';
class User {
  constructor(name) {
    this.name = name;
  }
  sapa() {
    return 'hai';
  }
  static buat() {
    return new User('baru');
  }
}
const user = new User('A');
const config = {
  host: 'localhost',
  port: 8080,
  connect() {
    return true;
  },
};
export default User;
''';
      final file = indexSourceFile(
        path: 'src/user.js',
        languageId: 'js',
        text: source,
      );
      expect(file.topLevelNamed('hitungTotal')?.kind, SymbolKind.function);
      expect(file.topLevelNamed('hitungTotal')?.exported, isTrue);
      expect(file.topLevelNamed('API_URL')?.kind, SymbolKind.variable);
      expect(file.topLevelNamed('User')?.kind, SymbolKind.classType);
      expect(file.defaultExportName, 'User');
      expect(file.typedVariables['user'], 'User');
      expect(file.memberNamed('User', 'sapa')?.kind, SymbolKind.method);
      expect(file.memberNamed('User', 'buat')?.kind, SymbolKind.method);
      expect(file.memberNamed('User', 'constructor'), isNull);
      expect(file.memberNamed('config', 'host')?.kind, SymbolKind.property);
      expect(file.memberNamed('config', 'port')?.kind, SymbolKind.property);
      expect(file.memberNamed('config', 'connect')?.kind, SymbolKind.method);
      expect(file.classRangeAt(source.indexOf("return 'hai'")), isNotNull);
    });

    test('mengambil import default, named, namespace, dan require', () {
      const source = '''
import User, { hitungTotal as total, format } from './utils';
import * as api from '../api/client';
const fs = require('fs');
const { join, resolve: fixPath } = require('path');
''';
      final file = indexSourceFile(
        path: 'src/app.js',
        languageId: 'js',
        text: source,
      );
      final user = file.importNamed('User');
      expect(user?.isDefault, isTrue);
      expect(user?.specifier, './utils');
      final total = file.importNamed('total');
      expect(total?.importedName, 'hitungTotal');
      expect(total?.specifier, './utils');
      expect(file.importNamed('format')?.importedName, 'format');
      final api = file.importNamed('api');
      expect(api?.isNamespace, isTrue);
      expect(api?.specifier, '../api/client');
      expect(file.importNamed('fs')?.isNamespace, isTrue);
      expect(file.importNamed('join')?.importedName, 'join');
      expect(file.importNamed('fixPath')?.importedName, 'resolve');
    });

    test('TypeScript: tipe parameter, interface, enum, dan JSX className', () {
      const source = '''
interface Props {
  title: string;
  onClick?: () => void;
}
enum Warna {
  Merah,
  Hijau,
}
type Kartu = {
  nama: string;
  ukuran: number;
};
function render(props: Props, warna: Warna) {
  return <div className="card aktif" id="utama">{props.title}</div>;
}
''';
      final file = indexSourceFile(
        path: 'src/Card.tsx',
        languageId: 'tsx',
        text: source,
      );
      expect(file.topLevelNamed('Props')?.kind, SymbolKind.classType);
      expect(file.memberNamed('Props', 'title')?.kind, SymbolKind.property);
      expect(file.memberNamed('Props', 'onClick')?.kind, SymbolKind.property);
      expect(file.memberNamed('Warna', 'Merah')?.kind, SymbolKind.property);
      expect(file.memberNamed('Kartu', 'nama')?.kind, SymbolKind.property);
      expect(file.typedVariables['props'], 'Props');
      expect(file.typedVariables['warna'], 'Warna');
      expect(file.usedClasses, containsAll(<String>['card', 'aktif']));
      expect(file.usedIds, contains('utama'));
    });
  });

  group('ekstraksi CSS dan HTML', () {
    test('CSS mengambil class dan id dari selector', () {
      const source = '''
.card { color: red; }
#header { padding: 8px; }
@media (max-width: 600px) {
  .card-title:hover { color: blue; }
}
''';
      final file = indexSourceFile(
        path: 'styles.css',
        languageId: 'css',
        text: source,
      );
      final classes = file.symbols
          .where((symbol) => symbol.kind == SymbolKind.cssClass)
          .map((symbol) => symbol.name)
          .toSet();
      final ids = file.symbols
          .where((symbol) => symbol.kind == SymbolKind.cssId)
          .map((symbol) => symbol.name)
          .toSet();
      expect(classes, containsAll(<String>['card', 'card-title']));
      expect(ids, contains('header'));
    });

    test('HTML mengambil class/id dan blok style inline', () {
      const source = '''
<html>
<head><style>.inline-box { color: red; } #inline-id { color: blue; }</style></head>
<body><div class="card hero" id="utama"></div></body>
</html>
''';
      final file = indexSourceFile(
        path: 'index.html',
        languageId: 'html',
        text: source,
      );
      expect(file.usedClasses, containsAll(<String>['card', 'hero']));
      expect(file.usedIds, contains('utama'));
      final classes = file.symbols
          .where((symbol) => symbol.kind == SymbolKind.cssClass)
          .map((symbol) => symbol.name)
          .toSet();
      expect(classes, contains('inline-box'));
      expect(
        file.symbols.any(
          (symbol) =>
              symbol.kind == SymbolKind.cssId && symbol.name == 'inline-id',
        ),
        isTrue,
      );
    });
  });

  group('ProjectIndex agregat', () {
    test('menggabungkan definisi, pemakaian CSS, dan member', () {
      final js = indexSourceFile(
        path: 'src/user.js',
        languageId: 'js',
        text: '''
export class User {
  sapa() { return 'hai'; }
}
export function halo() { return 'halo'; }
export default User;
''',
      );
      final css = indexSourceFile(
        path: 'styles.css',
        languageId: 'css',
        text: '.card { color: red; } #utama { color: black; }',
      );
      final html = indexSourceFile(
        path: 'index.html',
        languageId: 'html',
        text: '<div class="kartu card" id="utama"></div>',
      );
      final index = ProjectIndex.fromFiles(
        <FileIndex>[js, css, html],
        paths: <String>['src/user.js', 'styles.css', 'index.html'],
      );

      expect(index.topLevelDefinitionsNamed('halo'), hasLength(1));
      expect(index.membersOf('User').map((s) => s.name), contains('sapa'));
      expect(
        index.classSources.map((source) => source.name),
        containsAll(<String>['card', 'kartu']),
      );
      final kartu = index.classSources.firstWhere((s) => s.name == 'kartu');
      expect(kartu.isDefinition, isFalse);
      expect(kartu.path, 'index.html');
      expect(index.cssClassDefinition('card')?.path, 'styles.css');
      expect(index.cssIdDefinition('utama')?.path, 'styles.css');

      index.replaceFile(
        indexSourceFile(
          path: 'src/extra.js',
          languageId: 'js',
          text: 'export const baru = 1;',
        ),
      );
      expect(index.topLevelDefinitionsNamed('baru'), hasLength(1));
      index.removeFile('src/extra.js');
      expect(index.topLevelDefinitionsNamed('baru'), isEmpty);
    });
  });
}
