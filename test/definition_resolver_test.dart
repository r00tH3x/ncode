import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/definition_resolver.dart';
import 'package:ncode/core/project_index.dart';

void main() {
  test('definisi lokal fungsi dan variabel di file yang sama', () {
    const text = '''
const nilai = 1;
function halo() {
  return nilai;
}
halo();
''';
    final index = ProjectIndex.fromFiles(
      <FileIndex>[
        indexSourceFile(path: 'app.js', languageId: 'js', text: text),
      ],
    );
    final target = resolveDefinition(
      index: index,
      languageId: 'js',
      text: text,
      cursor: text.lastIndexOf('halo') + 1,
      currentPath: 'app.js',
    );
    expect(target, isNotNull);
    expect(target!.isCurrentFile, isTrue);
    expect(target.offset, text.indexOf('halo'));

    final variable = resolveDefinition(
      index: index,
      languageId: 'js',
      text: text,
      cursor: text.indexOf('return nilai') + 'return '.length,
      currentPath: 'app.js',
    );
    expect(variable?.offset, text.indexOf('nilai'));
  });

  test('definisi lewat import lintas file', () {
    const utils = '''
export function hitungTotal(items) {
  return items.length;
}
''';
    const app = '''
import { hitungTotal } from './utils';
hitungTotal([]);
''';
    final utilsIndex =
        indexSourceFile(path: 'src/utils.js', languageId: 'js', text: utils);
    final appIndex =
        indexSourceFile(path: 'src/app.js', languageId: 'js', text: app);
    final project = ProjectIndex.fromFiles(
      <FileIndex>[utilsIndex, appIndex],
      paths: <String>['src/utils.js', 'src/app.js'],
    );
    final target = resolveDefinition(
      index: project,
      languageId: 'js',
      text: app,
      cursor: app.lastIndexOf('hitungTotal') + 2,
      currentPath: 'src/app.js',
    );
    expect(target, isNotNull);
    expect(target!.path, 'src/utils.js');
    expect(target.isCurrentFile, isFalse);
    expect(target.offset, utils.indexOf('hitungTotal'));
  });

  test('definisi member memakai tipe variabel dan import class', () {
    const user = '''
export class User {
  sapa() {
    return 'hai';
  }
}
''';
    const app = '''
import { User } from './user';
const u = new User();
u.sapa();
''';
    final userIndex = indexSourceFile(
      path: 'src/user.js',
      languageId: 'js',
      text: user,
    );
    final appIndex = indexSourceFile(
      path: 'src/app.js',
      languageId: 'js',
      text: app,
    );
    final project = ProjectIndex.fromFiles(
      <FileIndex>[userIndex, appIndex],
      paths: <String>['src/user.js', 'src/app.js'],
    );
    final target = resolveDefinition(
      index: project,
      languageId: 'js',
      text: app,
      cursor: app.lastIndexOf('sapa') + 1,
      currentPath: 'src/app.js',
    );
    expect(target, isNotNull);
    expect(target!.path, 'src/user.js');
    expect(target.offset, user.indexOf('sapa'));
  });

  test('definisi this.method di dalam class', () {
    const text = '''
class Panel {
  buka() {
    this.buka();
  }
}
''';
    final index = ProjectIndex.fromFiles(
      <FileIndex>[
        indexSourceFile(path: 'panel.js', languageId: 'js', text: text),
      ],
    );
    final target = resolveDefinition(
      index: index,
      languageId: 'js',
      text: text,
      cursor: text.lastIndexOf('buka') + 1,
      currentPath: 'panel.js',
    );
    expect(target?.isCurrentFile, isTrue);
    expect(target?.offset, text.indexOf('buka'));
  });

  test('definisi class CSS dari atribut HTML', () {
    const css = '''
.card { color: red; }
''';
    const html = '<div class="card"></div>';
    final cssIndex =
        indexSourceFile(path: 'styles.css', languageId: 'css', text: css);
    final htmlIndex =
        indexSourceFile(path: 'index.html', languageId: 'html', text: html);
    final project = ProjectIndex.fromFiles(
      <FileIndex>[cssIndex, htmlIndex],
      paths: <String>['styles.css', 'index.html'],
    );
    final target = resolveDefinition(
      index: project,
      languageId: 'html',
      text: html,
      cursor: html.indexOf('card'),
      currentPath: 'index.html',
    );
    expect(target, isNotNull);
    expect(target!.path, 'styles.css');
    expect(target.offset, css.indexOf('.card'));
    expect(
        definitionTokenAt(
                text: html, cursor: html.indexOf('card'), languageId: 'html')
            ?.text,
        'card');
  });

  test('token tidak dikenal mengembalikan null', () {
    const text = 'tidakAda();';
    final index = ProjectIndex.fromFiles(
      <FileIndex>[
        indexSourceFile(path: 'app.js', languageId: 'js', text: text),
      ],
    );
    final target = resolveDefinition(
      index: index,
      languageId: 'js',
      text: text,
      cursor: 2,
      currentPath: 'app.js',
    );
    expect(target, isNull);
  });
}
