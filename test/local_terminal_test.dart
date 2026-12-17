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

  group('pelengkapan terminal', () {
    test('mengenali perintah pertama dan argumen path', () {
      final command = parseTerminalCompletion('cd', 2);
      expect(command.isCommand, isTrue);
      expect(command.token, 'cd');
      expect(command.tokenStart, 0);

      final arg = parseTerminalCompletion('cd li', 5);
      expect(arg.isCommand, isFalse);
      expect(arg.command, 'cd');
      expect(arg.directoriesOnly, isTrue);
      expect(arg.token, 'li');
      expect(arg.tokenStart, 3);

      final open = parseTerminalCompletion('open lib/ma', 11);
      expect(open.command, 'open');
      expect(open.directoriesOnly, isFalse);
      expect(open.token, 'lib/ma');
    });

    test('mengenali kutip dan kursor di tengah baris', () {
      final quoted = parseTerminalCompletion('cd "My Fo', 9);
      expect(quoted.quote, '"');
      expect(quoted.token, 'My Fo');
      expect(quoted.tokenStart, 3);

      final middle = parseTerminalCompletion('cd li && pwd', 5);
      expect(middle.token, 'li');
      expect(middle.tokenStart, 3);
      expect(middle.cursor, 5);
    });

    test('melengkapi nama perintah bawaan', () {
      final names = buildTerminalCommandCompletions('c')
          .map((item) => item.value)
          .toList();
      expect(names, <String>['cd', 'clear']);
      expect(buildTerminalCommandCompletions('zz'), isEmpty);
    });

    test('melengkapi path: folder dulu, filter prefix, sembunyikan dotfile',
        () {
      const entries = <TerminalPathEntry>[
        TerminalPathEntry('lib', isDirectory: true),
        TerminalPathEntry('logs.txt', isDirectory: false),
        TerminalPathEntry('lint.txt', isDirectory: false),
        TerminalPathEntry('Lint.txt', isDirectory: false),
        TerminalPathEntry('.env', isDirectory: false),
        TerminalPathEntry('list', isDirectory: true),
      ];
      final result = buildTerminalPathCompletions(
        token: 'li',
        entries: entries,
        directoriesOnly: false,
      );
      expect(
        result.map((item) => item.value).toList(),
        <String>['lib/', 'list/', 'lint.txt'],
      );
      expect(result.first.isDirectory, isTrue);

      final onlyDirs = buildTerminalPathCompletions(
        token: 'li',
        entries: entries,
        directoriesOnly: true,
      );
      expect(
        onlyDirs.map((item) => item.value).toList(),
        <String>['lib/', 'list/'],
      );

      final hidden = buildTerminalPathCompletions(
        token: '.e',
        entries: entries,
        directoriesOnly: false,
      );
      expect(hidden.map((item) => item.value).toList(), <String>['.env']);

      final nested = buildTerminalPathCompletions(
        token: 'lib/co',
        entries: const <TerminalPathEntry>[
          TerminalPathEntry('core', isDirectory: true),
          TerminalPathEntry('config.json', isDirectory: false),
        ],
        directoriesOnly: false,
      );
      expect(
        nested.map((item) => item.value).toList(),
        <String>['lib/core/', 'lib/config.json'],
      );
    });

    test('menerapkan saran: folder diberi slash, file diberi spasi', () {
      final dirQuery = parseTerminalCompletion('cd li', 5);
      final dir = applyTerminalCompletion(
        input: 'cd li',
        query: dirQuery,
        suggestion: const TerminalCompletionSuggestion(
          value: 'lib/',
          display: 'lib/',
          isDirectory: true,
          isCommand: false,
        ),
      );
      expect(dir.text, 'cd lib/');
      expect(dir.cursor, 7);

      final fileQuery = parseTerminalCompletion('open re', 7);
      final file = applyTerminalCompletion(
        input: 'open re',
        query: fileQuery,
        suggestion: const TerminalCompletionSuggestion(
          value: 'readme.md',
          display: 'readme.md',
          isDirectory: false,
          isCommand: false,
        ),
      );
      expect(file.text, 'open readme.md ');
      expect(file.cursor, 15);
    });

    test('menerapkan kutip untuk nama berisi spasi dan perintah', () {
      final query = parseTerminalCompletion('cd My', 5);
      final dir = applyTerminalCompletion(
        input: 'cd My',
        query: query,
        suggestion: const TerminalCompletionSuggestion(
          value: 'My Folder/',
          display: 'My Folder/',
          isDirectory: true,
          isCommand: false,
        ),
      );
      expect(dir.text, "cd 'My Folder/'");
      expect(dir.cursor, 15);

      final quotedQuery = parseTerminalCompletion("cd 'My Folder/'", 15);
      expect(quotedQuery.token, 'My Folder/');
      expect(quotedQuery.quote, "'");
      final child = applyTerminalCompletion(
        input: "cd 'My Folder/'",
        query: quotedQuery,
        suggestion: const TerminalCompletionSuggestion(
          value: 'My Folder/Sub Folder/',
          display: 'Sub Folder/',
          isDirectory: true,
          isCommand: false,
        ),
      );
      expect(child.text, "cd 'My Folder/Sub Folder/'");
      expect(child.cursor, 26);

      final doubleQuery = parseTerminalCompletion('cd "My Folder/', 14);
      expect(doubleQuery.token, 'My Folder/');
      expect(doubleQuery.quote, '"');
      final file = applyTerminalCompletion(
        input: 'cd "My Folder/',
        query: doubleQuery,
        suggestion: const TerminalCompletionSuggestion(
          value: 'My Folder/file name.txt',
          display: 'file name.txt',
          isDirectory: false,
          isCommand: false,
        ),
      );
      expect(file.text, 'cd "My Folder/file name.txt" ');
      expect(file.cursor, 29);

      final commandQuery = parseTerminalCompletion('cl', 2);
      final command = applyTerminalCompletion(
        input: 'cl',
        query: commandQuery,
        suggestion: const TerminalCompletionSuggestion(
          value: 'clear',
          display: 'clear',
          isDirectory: false,
          isCommand: true,
        ),
      );
      expect(command.text, 'clear ');
      expect(command.cursor, 6);
    });

    test('mengutip karakter shell berbahaya dan membuka escape', () {
      final query = parseTerminalCompletion('cat a', 5);
      final dollar = applyTerminalCompletion(
        input: 'cat a',
        query: query,
        suggestion: const TerminalCompletionSuggestion(
          value: 'a\$b.txt',
          display: 'a\$b.txt',
          isDirectory: false,
          isCommand: false,
        ),
      );
      expect(dollar.text, "cat 'a\$b.txt' ");

      final singleQuery = parseTerminalCompletion('cd it', 5);
      final both = applyTerminalCompletion(
        input: 'cd it',
        query: singleQuery,
        suggestion: const TerminalCompletionSuggestion(
          value: "it's \$HOME/",
          display: "it's \$HOME/",
          isDirectory: true,
          isCommand: false,
        ),
      );
      expect(both.text, 'cd "it\'s \\\$HOME/"');
      final parsed = parseTerminalLine(both.text);
      expect(parsed.name, 'cd');
      expect(parsed.argument, "it's \$HOME/");

      final roundTrip = parseTerminalCompletion(both.text, both.cursor);
      expect(roundTrip.token, "it's \$HOME/");
    });

    test('riwayat bisa diisi dari entri persisten', () {
      final history = TerminalHistory(
        maxEntries: 3,
        initialEntries: <String>['a', 'b', 'c', 'd'],
      );
      expect(history.entries, <String>['b', 'c', 'd']);
      expect(history.previous(), 'd');
    });
  });
}
