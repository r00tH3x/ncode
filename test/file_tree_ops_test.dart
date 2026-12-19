import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/file_tree_ops.dart';
import 'package:ncode/models/workspace_entry.dart';

WorkspaceEntry _file(String name, String dir) {
  final path = '$dir/$name';
  return WorkspaceEntry(
    name: name,
    path: path,
    relativePath: name,
    isDirectory: false,
    size: 1,
    children: const <WorkspaceEntry>[],
  );
}

WorkspaceEntry _dir(
  String name,
  String path,
  String relativePath, {
  List<WorkspaceEntry> children = const <WorkspaceEntry>[],
}) {
  return WorkspaceEntry(
    name: name,
    path: path,
    relativePath: relativePath,
    isDirectory: true,
    size: 0,
    children: children,
  );
}

void main() {
  test('isSameOrDescendantPath memahami batas folder', () {
    expect(isSameOrDescendantPath('/r/src/a.dart', '/r/src'), isTrue);
    expect(isSameOrDescendantPath('/r/src', '/r/src/'), isTrue);
    expect(isSameOrDescendantPath('/r/src2/a.dart', '/r/src'), isFalse);
    expect(isSameOrDescendantPath('/r', '/r/src'), isFalse);
    expect(isSameOrDescendantPath('/', '/'), isTrue);
  });

  test('parentDirectoryOf mengambil folder induk', () {
    expect(parentDirectoryOf('/r/src/a.dart'), '/r/src');
    expect(parentDirectoryOf('/r/src/'), '/r');
    expect(parentDirectoryOf('/r'), '/');
    expect(parentDirectoryOf('rel/a.dart'), 'rel');
    expect(parentDirectoryOf('/a'), '/');
    expect(parentDirectoryOf('tanpa-folder'), '');
  });

  test('folder tujuan memindahkan folder di akar', () {
    final ui = _dir('ui', '/r/src/ui', 'src/ui');
    final src = _dir(
      'src',
      '/r/src',
      'src',
      children: <WorkspaceEntry>[ui, _file('main.dart', '/r/src')],
    );
    final assets = _dir('assets', '/r/assets', 'assets');
    final tree = _dir('/r', '/r', '', children: <WorkspaceEntry>[
      _file('index.html', '/r'),
      src,
      assets,
    ]);

    final moves = buildFolderDestinations(
      rootPath: '/r',
      tree: tree,
      sourcePath: '/r/src',
      sourceIsDirectory: true,
      forMove: true,
    );
    expect(moves.map((d) => d.path).toList(), <String>['/r/assets']);
    expect(moves.single.depth, 1);
    expect(moves.single.isRoot, isFalse);

    final copies = buildFolderDestinations(
      rootPath: '/r',
      tree: tree,
      sourcePath: '/r/src',
      sourceIsDirectory: true,
      forMove: false,
    );
    expect(
      copies.map((d) => d.path).toList(),
      <String>['/r', '/r/assets'],
    );
    expect(copies.first.isRoot, isTrue);
    expect(copies.first.depth, 0);
    expect(copies.last.depth, 1);
  });

  test('folder tujuan untuk file memindahkan dan menyalin', () {
    final ui = _dir('ui', '/r/src/ui', 'src/ui');
    final src = _dir(
      'src',
      '/r/src',
      'src',
      children: <WorkspaceEntry>[ui, _file('main.dart', '/r/src')],
    );
    final assets = _dir('assets', '/r/assets', 'assets');
    final tree = _dir('/r', '/r', '', children: <WorkspaceEntry>[
      _file('index.html', '/r'),
      src,
      assets,
    ]);

    final atRoot = buildFolderDestinations(
      rootPath: '/r',
      tree: tree,
      sourcePath: '/r/index.html',
      sourceIsDirectory: false,
      forMove: true,
    );
    expect(
      atRoot.map((d) => d.path).toList(),
      <String>['/r/src', '/r/src/ui', '/r/assets'],
    );
    expect(atRoot[1].depth, 2);
    expect(atRoot[1].relativePath, 'src/ui');

    final inSrc = buildFolderDestinations(
      rootPath: '/r',
      tree: tree,
      sourcePath: '/r/src/main.dart',
      sourceIsDirectory: false,
      forMove: true,
    );
    expect(
      inSrc.map((d) => d.path).toList(),
      <String>['/r', '/r/src/ui', '/r/assets'],
    );

    final copyInRoot = buildFolderDestinations(
      rootPath: '/r',
      tree: tree,
      sourcePath: '/r/index.html',
      sourceIsDirectory: false,
      forMove: false,
    );
    expect(copyInRoot.first.path, '/r');
    expect(copyInRoot.length, 4);
  });

  test('daftar folder untuk dialog pembuatan item', () {
    final ui = _dir('ui', '/r/src/ui', 'src/ui');
    final src = _dir(
      'src',
      '/r/src',
      'src',
      children: <WorkspaceEntry>[ui, _file('main.dart', '/r/src')],
    );
    final assets = _dir('assets', '/r/assets', 'assets');
    final tree = _dir('/r', '/r', '', children: <WorkspaceEntry>[
      _file('index.html', '/r'),
      src,
      assets,
    ]);

    final choices = buildFolderChoices(rootPath: '/r/', tree: tree);
    expect(
      choices.map((choice) => choice.path).toList(),
      <String>['/r', '/r/src', '/r/src/ui', '/r/assets'],
    );
    expect(choices.first.isRoot, isTrue);
    expect(choices[1].depth, 1);
    expect(choices[2].depth, 2);
    expect(choices[2].relativePath, 'src/ui');
    expect(buildFolderChoices(rootPath: '', tree: tree), isEmpty);
  });

  test('root kosong atau tree null ditangani aman', () {
    expect(
      buildFolderDestinations(
        rootPath: '',
        tree: null,
        sourcePath: '/r/a',
        sourceIsDirectory: false,
        forMove: false,
      ),
      isEmpty,
    );
    final rootOnly = buildFolderDestinations(
      rootPath: '/r/',
      tree: null,
      sourcePath: '/r/a.dart',
      sourceIsDirectory: false,
      forMove: false,
    );
    expect(rootOnly.single.path, '/r');
    expect(rootOnly.single.isRoot, isTrue);
  });
}
