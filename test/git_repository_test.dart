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

  Map<String, GitChangeKind?> stagedOf(GitStatus status) {
    return <String, GitChangeKind?>{
      for (final entry in status.entries) entry.path: entry.staged,
    };
  }

  Map<String, GitChangeKind?> unstagedOf(GitStatus status) {
    return <String, GitChangeKind?>{
      for (final entry in status.entries) entry.path: entry.unstaged,
    };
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
    expect(await repo.branches(), hasLength(1));
  });

  test('blob memakai hash Git yang sama dengan git asli', () async {
    await write('hello.txt', 'hello\n');
    await repo.stageAll();
    await repo.commitStaged('Pertama');

    final tree = await repo.headTree();
    expect(tree['hello.txt'], 'ce013625030ba8dba906f756967f9e9ca394464a');
  });

  test('stage, unstage, dan status memisahkan index dari working tree',
      () async {
    await write('a.txt', 'satu\n');
    await write('b.txt', 'dua\n');
    var status = await repo.status();
    expect(
      status.untracked.map((entry) => entry.path),
      containsAll(<String>['a.txt', 'b.txt', '.gitignore']),
    );
    expect(status.staged, isEmpty);

    await repo.stageFile('a.txt');
    status = await repo.status();
    expect(stagedOf(status)['a.txt'], GitChangeKind.added);
    expect(unstagedOf(status)['a.txt'], isNull);

    await write('a.txt', 'satu diubah\n');
    status = await repo.status();
    expect(stagedOf(status)['a.txt'], GitChangeKind.added);
    expect(unstagedOf(status)['a.txt'], GitChangeKind.modified);

    await repo.unstageFile('a.txt');
    status = await repo.status();
    expect(stagedOf(status)['a.txt'], isNull);
    expect(unstagedOf(status)['a.txt'], GitChangeKind.added);
  });

  test('commit hanya menyimpan file yang di-stage', () async {
    await write('a.txt', 'versi satu\n');
    await write('b.txt', 'versi satu\n');
    await repo.stageAll();
    await repo.commitStaged('Awal');

    await write('a.txt', 'versi dua\n');
    await write('b.txt', 'versi dua\n');
    await repo.stageFile('a.txt');
    final commit = await repo.commitStaged('Hanya a');

    final tree = await repo.headTree();
    expect(
      utf8.decode((await repo.fileAtCommit(commit.hash, 'a.txt'))!),
      'versi dua\n',
    );
    expect(
      utf8.decode((await repo.fileAtCommit(commit.hash, 'b.txt'))!),
      'versi satu\n',
    );
    expect(tree['a.txt'], isNot(tree['b.txt']));
    final status = await repo.status();
    expect(status.staged, isEmpty);
    expect(unstagedOf(status)['b.txt'], GitChangeKind.modified);
  });

  test('file baru, diubah, dan dihapus terdeteksi setelah commit', () async {
    await write('a.txt', 'satu\n');
    await write('lib/b.dart', 'dua\n');
    await repo.stageAll();
    await repo.commitStaged('Awal');
    expect((await repo.status()).isClean, isTrue);

    await write('a.txt', 'satu lagi\n');
    await write('baru.txt', 'baru\n');
    await File('${temp.path}/lib/b.dart').delete();
    await repo.stageAll();

    final status = await repo.status();
    expect(stagedOf(status)['a.txt'], GitChangeKind.modified);
    expect(stagedOf(status)['baru.txt'], GitChangeKind.added);
    expect(stagedOf(status)['lib/b.dart'], GitChangeKind.deleted);
    expect((await repo.status()).unstaged, isEmpty);
  });

  test('commitAll men-stage semua lalu commit', () async {
    await write('a.txt', 'satu\n');
    final first = await repo.commitAll('Pertama');
    expect(first.shortHash.length, 7);
    expect((await repo.status()).isClean, isTrue);
  });

  test('amend mengganti commit terakhir dan mempertahankan parent', () async {
    await write('a.txt', 'satu\n');
    final first = await repo.commitAll('Pertama');
    await write('a.txt', 'dua\n');
    await repo.stageFile('a.txt');
    final amended = await repo.amendCommit('Pertama (diperbaiki)');

    expect(amended.hash, isNot(first.hash));
    expect(amended.parent, first.parent);
    final log = await repo.log();
    expect(log, hasLength(1));
    expect(log.first.message, 'Pertama (diperbaiki)');
    expect(
      utf8.decode((await repo.fileAtHead('a.txt'))!),
      'dua\n',
    );
  });

  test('undo commit mempertahankan perubahan di disk', () async {
    await write('a.txt', 'satu\n');
    final first = await repo.commitAll('Pertama');
    await write('a.txt', 'dua\n');
    await repo.commitAll('Kedua');
    await repo.undoLastCommit();

    expect(await repo.headCommit(), first.hash);
    expect(await File('${temp.path}/a.txt').readAsString(), 'dua\n');
    final status = await repo.status();
    expect(status.staged, isEmpty);
    expect(unstagedOf(status)['a.txt'], GitChangeKind.modified);
  });

  test('branch baru bisa dipindah, digabung, dan dihapus', () async {
    await write('a.txt', 'utama\n');
    await repo.commitAll('Awal');
    await repo.createBranch('fitur');
    expect((await repo.branches()).map((branch) => branch.name),
        containsAll(<String>['main', 'fitur']));

    await repo.switchBranch('fitur');
    expect(await repo.currentBranch(), 'fitur');
    await write('fitur.txt', 'baru\n');
    await repo.commitAll('Kerja di fitur');

    await repo.switchBranch('main');
    expect(await repo.currentBranch(), 'main');
    expect(await File('${temp.path}/fitur.txt').exists(), isFalse);
    expect(await File('${temp.path}/a.txt').exists(), isTrue);

    await expectLater(
      repo.deleteBranch('fitur'),
      throwsA(isA<GitBranchNotMerged>()),
    );
    await repo.deleteBranch('fitur', force: true);
    expect((await repo.branches()).map((branch) => branch.name),
        isNot(contains('fitur')));
  });

  test('file untracked boleh ikut pindah branch selama tidak bentrok',
      () async {
    await write('a.txt', 'utama\n');
    await repo.commitAll('Awal');
    await repo.createBranch('fitur');
    await write('catatan.txt', 'belum dilacak\n');

    await repo.switchBranch('fitur');
    expect(await File('${temp.path}/catatan.txt').exists(), isTrue);

    await repo.switchBranch('main');
    await write('bentrok.txt', 'di main\n');
    await repo.switchBranch('fitur');
    await write('bentrok.txt', 'di fitur\n');
    await repo.commitAll('Tambah bentrok');
    await repo.switchBranch('main');
    await write('bentrok.txt', 'untracked di main\n');

    await expectLater(
      repo.switchBranch('fitur'),
      throwsA(isA<GitWorkingTreeDirty>()),
    );
    expect(await repo.currentBranch(), 'main');
    expect(
      await File('${temp.path}/bentrok.txt').readAsString(),
      'untracked di main\n',
    );
  });

  test('undo commit pertama mengosongkan branch tanpa menghapus file',
      () async {
    await write('a.txt', 'satu\n');
    await repo.commitAll('Pertama');
    await repo.undoLastCommit();

    expect(await repo.headCommit(), isNull);
    expect(await File('${temp.path}/a.txt').readAsString(), 'satu\n');
    final status = await repo.status();
    expect(status.untracked.map((entry) => entry.path), contains('a.txt'));
    expect(status.staged, isEmpty);
  });

  test('pindah branch ditolak kalau working tree kotor', () async {
    await write('a.txt', 'satu\n');
    await repo.commitAll('Awal');
    await repo.createBranch('fitur');
    await write('a.txt', 'belum disimpan\n');

    await expectLater(
      repo.switchBranch('fitur'),
      throwsA(isA<GitWorkingTreeDirty>()),
    );
    expect(await repo.currentBranch(), 'main');
  });

  test('nama branch divalidasi', () {
    expect(GitRepository.branchNameError('fitur/login'), isNull);
    expect(GitRepository.branchNameError('fitur-2'), isNull);
    expect(GitRepository.branchNameError(''), isNotNull);
    expect(GitRepository.branchNameError('-fitur'), isNotNull);
    expect(GitRepository.branchNameError('fitur..lama'), isNotNull);
    expect(GitRepository.branchNameError('fitur baru'), isNotNull);
    expect(GitRepository.branchNameError('fitur.lock'), isNotNull);
  });

  test('pulihkan proyek dari commit lama membuat commit baru', () async {
    await write('a.txt', 'versi satu\n');
    final first = await repo.commitAll('Versi satu');
    await write('a.txt', 'versi dua\n');
    await write('baru.txt', 'baru\n');
    await repo.commitAll('Versi dua');

    final restored = await repo.restoreProjectFromCommit(first.hash);
    expect(await File('${temp.path}/a.txt').readAsString(), 'versi satu\n');
    expect(await File('${temp.path}/baru.txt').exists(), isFalse);
    expect(restored.message, 'Pulihkan ke ${first.shortHash}');
    expect(await repo.log(), hasLength(3));
    expect((await repo.status()).isClean, isTrue);
  });

  test('buang perubahan mengembalikan file ke index atau menghapus untracked',
      () async {
    await write('a.txt', 'satu\n');
    await repo.commitAll('Awal');
    await write('a.txt', 'diubah\n');
    await repo.stageFile('a.txt');
    await write('a.txt', 'diubah lagi\n');
    await write('baru.txt', 'sementara\n');

    await repo.discardWorkingFile('a.txt');
    expect(await File('${temp.path}/a.txt').readAsString(), 'diubah\n');
    await repo.discardWorkingFile('baru.txt');
    expect(await File('${temp.path}/baru.txt').exists(), isFalse);
    expect(stagedOf(await repo.status())['a.txt'], GitChangeKind.modified);
  });

  test('identitas Git disimpan dan dipakai pada commit', () async {
    await repo.setUser('Budi', 'budi@example.com');
    final user = await repo.user();
    expect(user.name, 'Budi');
    expect(user.email, 'budi@example.com');

    await write('a.txt', 'satu\n');
    final commit = await repo.commitAll('Dengan identitas');
    expect(commit.author, 'Budi');
    expect(commit.email, 'budi@example.com');

    await expectLater(
      repo.setUser('', 'tanpa-email'),
      throwsA(isA<GitObjectException>()),
    );
    await expectLater(
      repo.setUser('Nama', 'bukan-email'),
      throwsA(isA<GitObjectException>()),
    );
  });

  test('riwayat file hanya menampilkan commit yang menyentuh file', () async {
    await write('a.txt', 'satu\n');
    await write('b.txt', 'satu\n');
    await repo.commitAll('Awal');
    await write('a.txt', 'dua\n');
    await repo.commitAll('Ubah a');
    await write('b.txt', 'dua\n');
    await repo.commitAll('Ubah b');

    final history = await repo.fileHistory('a.txt');
    expect(history.map((commit) => commit.message), <String>['Ubah a', 'Awal']);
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

  test('commit tanpa perubahan dan pesan kosong ditolak', () async {
    await write('a.txt', 'satu\n');
    await repo.commitAll('Awal');

    await expectLater(
      repo.commitStaged('Kosong'),
      throwsA(isA<GitNothingToCommit>()),
    );
    await write('a.txt', 'dua\n');
    await repo.stageFile('a.txt');
    await expectLater(
      repo.commitStaged('   '),
      throwsArgumentError,
    );
  });

  test('index dibaca ulang oleh repositori baru', () async {
    await write('src/main.dart', 'void main() {}\n');
    await write('README.md', '# Halo\n');
    await repo.stageAll();
    final index = await repo.indexTree();
    final reopened = GitRepository(temp.path);
    expect(await reopened.indexTree(), index);
    expect(index.keys, containsAll(<String>['src/main.dart', 'README.md']));
  });
}
