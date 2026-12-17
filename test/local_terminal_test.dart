import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/local_terminal.dart';

void main() {
  group('parseTerminalLine', () {
    test('memisahkan nama perintah dan argumen', () {
      final line = parseTerminalLine('  cd   folder baru  ');
      expect(line.name, 'cd');
      expect(line.argument, 'folder baru');
    });

    test('membuang kutip di awal dan akhir argumen', () {
      expect(
        parseTerminalLine('open "file dengan spasi.txt"').argument,
        'file dengan spasi.txt',
      );
      expect(
        parseTerminalLine("cd 'folder baru'").argument,
        'folder baru',
      );
    });

    test('baris kosong menghasilkan perintah kosong', () {
      final line = parseTerminalLine('   ');
      expect(line.isEmpty, isTrue);
      expect(line.name, '');
      expect(line.argument, '');
    });
  });

  group('path terminal', () {
    const root = '/data/user/0/com.nusacode.ncode/files/Ncode';

    test('menampilkan path singkat dengan ~', () {
      expect(terminalDisplayPath(root, root), '~');
      expect(terminalDisplayPath(root, '$root/lib'), '~/lib');
      expect(terminalDisplayPath(root, '$root/lib/core'), '~/lib/core');
      expect(terminalPrompt(root, root), r'~ $ ');
      expect(terminalPrompt(root, '$root/lib'), r'~/lib $ ');
    });

    test('cd tanpa argumen dan ~ kembali ke akar proyek', () {
      final empty = resolveTerminalDirectory(
        rootPath: root,
        currentPath: '$root/lib',
        argument: '',
      );
      expect(empty.ok, isTrue);
      expect(empty.path, root);

      final tilde = resolveTerminalDirectory(
        rootPath: root,
        currentPath: '$root/lib',
        argument: '~',
      );
      expect(tilde.path, root);
    });

    test('cd relatif, absolut di dalam proyek, dan ..', () {
      final relative = resolveTerminalDirectory(
        rootPath: root,
        currentPath: root,
        argument: 'lib/core',
      );
      expect(relative.path, '$root/lib/core');

      final up = resolveTerminalDirectory(
        rootPath: root,
        currentPath: '$root/lib/core',
        argument: '..',
      );
      expect(up.path, '$root/lib');

      final homeSub = resolveTerminalDirectory(
        rootPath: root,
        currentPath: root,
        argument: '~/lib',
      );
      expect(homeSub.path, '$root/lib');

      final absolute = resolveTerminalDirectory(
        rootPath: root,
        currentPath: '$root/lib',
        argument: '$root/test',
      );
      expect(absolute.path, '$root/test');
    });

    test('.. di akar proyek tetap di akar proyek', () {
      final result = resolveTerminalDirectory(
        rootPath: root,
        currentPath: root,
        argument: '..',
      );
      expect(result.ok, isTrue);
      expect(result.path, root);

      final deep = resolveTerminalDirectory(
        rootPath: root,
        currentPath: '$root/lib',
        argument: '../../..',
      );
      expect(deep.path, root);
    });

    test('path absolut di luar proyek ditolak', () {
      final result = resolveTerminalDirectory(
        rootPath: root,
        currentPath: root,
        argument: '/etc',
      );
      expect(result.ok, isFalse);
      expect(result.error, 'Path di luar proyek tidak diizinkan.');
    });

    test('home selain ~ ditolak dan root kosong ditolak', () {
      final home = resolveTerminalDirectory(
        rootPath: root,
        currentPath: root,
        argument: '~user',
      );
      expect(home.ok, isFalse);
      expect(home.error, 'Hanya ~ dan ~/... yang didukung.');

      final noRoot = resolveTerminalDirectory(
        rootPath: '  ',
        currentPath: root,
        argument: '',
      );
      expect(noRoot.ok, isFalse);
      expect(noRoot.error, 'Folder proyek tidak tersedia.');
    });

    test('open tidak boleh keluar proyek lewat ..', () {
      final result = resolveTerminalFile(
        rootPath: root,
        currentPath: '$root/lib',
        argument: '../../rahasia.txt',
      );
      expect(result.ok, isFalse);
      expect(result.error, 'Path di luar proyek tidak diizinkan.');

      final inside = resolveTerminalFile(
        rootPath: root,
        currentPath: '$root/lib',
        argument: 'core/main.dart',
      );
      expect(inside.ok, isTrue);
      expect(inside.path, '$root/lib/core/main.dart');
    });
  });

  group('TerminalHistory', () {
    test('navigasi atas dan bawah mengikuti riwayat', () {
      final history = TerminalHistory();
      history.add('ls');
      history.add('pwd');
      history.add('ls');

      expect(history.previous(), 'ls');
      expect(history.previous(), 'pwd');
      expect(history.previous(), 'ls');
      expect(history.previous(), 'ls');

      expect(history.next(), 'pwd');
      expect(history.next(), 'ls');
      expect(history.next(), '');
      expect(history.next(), '');
    });

    test('perintah berulang berturut-turut tidak digandakan', () {
      final history = TerminalHistory();
      history.add('ls');
      history.add('ls');
      history.add('  ');
      history.add('pwd');
      expect(history.entries, <String>['ls', 'pwd']);
    });

    test('riwayat dibatasi maxEntries dan cursor direset', () {
      final history = TerminalHistory(maxEntries: 3);
      history.add('a');
      history.add('b');
      history.add('c');
      history.add('d');
      expect(history.entries, <String>['b', 'c', 'd']);

      expect(history.previous(), 'd');
      expect(history.previous(), 'c');
      history.resetCursor();
      expect(history.previous(), 'd');
    });

    test('riwayat kosong mengembalikan null', () {
      final history = TerminalHistory();
      expect(history.isEmpty, isTrue);
      expect(history.previous(), isNull);
      expect(history.next(), isNull);
    });
  });
}
