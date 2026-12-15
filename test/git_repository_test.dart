import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/git_repository.dart';

void main() {
  late Directory temp;
  late GitRepository repo;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('ncode_git_');
    repo = GitRepository(temp.path);
    await repo.init();
  });

  tearDown(() async {
    if (await temp.exists()) {
      await temp.delete(recursive: true);
    }
  });

  Future<File> write(String path, String content) async {
    final file = File('${temp.path}/$path');
    await file.parent.create(recursive: true);
    await file.writeAsString(content);
    return file;
  }

  test('init membuat HEAD branch main dan .gitignore', () async {
    expect(await repo.isInitialized(), isTrue);
    expect(await repo.currentBranch(), 'main');
    expect(await repo.headCommit(), isNull);
    expect(
      await File('${temp.path}/.git/HEAD').readAsString(),
      'ref: refs/heads/main\n',
    );
    expect(await File('${temp.path}/.gitignore').exists(), isTrue);
  });

  test('blob memakai hash Git yang sama dengan git asli', () async {
    await write('hello.txt', 'hello\n');
    await repo.commitAll('Pertama');

    final tree = await repo.headTree();
    expect(
      tree['hello.txt'],
      'ce013625030ba8dba906f756967f9e9ca394464a',
    );
  });

  test('status mendeteksi file baru, diubah, dan dihapus', () async {
    await write('a.txt', 'satu\n');
    await write('lib/b.dart', 'dua\n');
    var status = await repo.status();
    final added = <String>{
      for (final change in status.changes)
        if (change.kind == GitChangeKind.added) change.path,
    };
    expect(added.containsAll(<String>['a.txt', 'lib/b.dart', '.gitignore']),
        isTrue);
    expect(
      status.changes.every((change) => change.kind == GitChangeKind.added),
      isTrue,
    );

    await repo.commitAll('Awal');
    status = await repo.status();
    expect(status.isClean, isTrue);
    expect(status.hasCommit, isTrue);

    await write('a.txt', 'satu lagi\n');
    await write('baru.txt', 'baru\n');
    await File('${temp.path}/lib/b.dart').delete();
    status = await repo.status();
    final kinds = <String, GitChangeKind>{
      for (final change in status.changes) change.path: change.kind,
    };
    expect(kinds['a.txt'], GitChangeKind.modified);
    expect(kinds['baru.txt'], GitChangeKind.added);
    expect(kinds['lib/b.dart'], GitChangeKind.deleted);
  });

  test('commit menyimpan pesan, parent, dan riwayat', () async {
    await write('a.txt', 'satu\n');
    final first = await repo.commitAll('Commit pertama');
    await write('a.txt', 'dua\n');
    final second = await repo.commitAll('Commit kedua\n\nDengan body.');

    expect(second.parent, first.hash);
    expect(second.message, 'Commit kedua\n\nDengan body.');
    final log = await repo.log();
    expect(log.length, 2);
    expect(log.first.hash, second.hash);
    expect(log.last.hash, first.hash);
    expect(log.first.shortHash.length, 7);
    expect(log.first.author, 'Ncode');
    expect(log.first.email, 'ncode@localhost');
  });

  test('commit tanpa perubahan ditolak', () async {
    await write('a.txt', 'satu\n');
    await repo.commitAll('Awal');

    await expectLater(
      repo.commitAll('Kosong'),
      throwsA(isA<GitNothingToCommit>()),
    );
  });

  test('folder yang diabaikan tidak ikut di-commit', () async {
    await write('a.txt', 'satu\n');
    await write('node_modules/pkg/index.js', 'x');
    await write('build/app.bin', 'x');
    await write('.dart_tool/cache', 'x');
    await repo.commitAll('Bersih');

    final tree = await repo.headTree();
    expect(tree.containsKey('a.txt'), isTrue);
    expect(tree.containsKey('.gitignore'), isTrue);
    expect(tree.length, 2);
  });

  test('fileAtHead, changesInCommit, dan restoreFile', () async {
    await write('catatan.txt', 'versi satu\n');
    final first = await repo.commitAll('Satu');
    await write('catatan.txt', 'versi dua\n');
    await write('tambahan.txt', 'baru\n');
    final second = await repo.commitAll('Dua');

    final head = await repo.fileAtHead('catatan.txt');
    expect(utf8.decode(head!), 'versi dua\n');

    final changes = await repo.changesInCommit(second.hash);
    final kinds = <String, GitChangeKind>{
      for (final change in changes) change.path: change.kind,
    };
    expect(kinds['catatan.txt'], GitChangeKind.modified);
    expect(kinds['tambahan.txt'], GitChangeKind.added);

    await write('catatan.txt', 'versi tiga\n');
    await repo.restoreFile('catatan.txt');
    expect(
      await File('${temp.path}/catatan.txt').readAsString(),
      'versi dua\n',
    );
    final restored = (await repo.status()).changes.map(
          (change) => change.path,
        );
    expect(restored, isNot(contains('catatan.txt')));
    expect(first.hash, isNot(second.hash));
  });

  test('dump/commit bisa dibaca ulang setelah repo dibuka lagi', () async {
    await write('src/main.dart', 'void main() {}\n');
    final commit = await repo.commitAll('Awal');
    final reopened = GitRepository(temp.path);
    expect(await reopened.headCommit(), commit.hash);
    expect(await reopened.currentBranch(), 'main');
    expect((await reopened.headTree())['src/main.dart'], isNotNull);
  });
}
