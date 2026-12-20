import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/plugin_workspace.dart';

void main() {
  group('path workspace plugin', () {
    test('menerima path relatif normal', () {
      expect(pluginWorkspacePath('lib/main.dart'), 'lib/main.dart');
      expect(pluginWorkspacePath('index.html'), 'index.html');
      expect(pluginWorkspacePath('lib/..a.dart'), 'lib/..a.dart');
    });

    test('menormalkan pemisah dan titik', () {
      expect(pluginWorkspacePath(r'lib\main.dart'), 'lib/main.dart');
      expect(pluginWorkspacePath('./lib//main.dart'), 'lib/main.dart');
      expect(pluginWorkspacePath('  lib/main.dart  '), 'lib/main.dart');
    });

    test('menolak path absolut, traversal, dan kosong', () {
      for (final raw in <String>[
        '',
        '   ',
        '/',
        '/etc/passwd',
        '../rahasia.txt',
        'lib/../../rahasia.txt',
        r'lib\..\..\rahasia.txt',
        'C:/Windows/win.ini',
        '.',
        './',
      ]) {
        expect(pluginWorkspacePath(raw), isNull, reason: raw);
      }
    });
  });
}
