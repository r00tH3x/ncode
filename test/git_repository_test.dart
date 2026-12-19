import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/git_lfs.dart';
import 'package:ncode/core/git_pack.dart';
import 'package:ncode/core/git_repository.dart';

bool _looksLikeLooseObjectDir(String path) {
  final name = path.replaceAll('\\', '/').split('/').last;
  return name.length == 2 && RegExp(r'^[0-9a-f]{2}$').hasMatch(name);
}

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

  test('rename ter-stage dikenali sebagai satu perubahan', () async {
    await write('lama.txt', 'isi yang sama\n');
    await repo.commitAll('Awal');

    await File('${temp.path}/lama.txt').rename('${temp.path}/baru.txt');
    await repo.stageAll();
    final status = await repo.status();

    expect(status.entries, hasLength(1));
    final entry = status.entries.single;
    expect(entry.path, 'baru.txt');
    expect(entry.oldPath, 'lama.txt');
    expect(entry.staged, GitChangeKind.renamed);
    expect(entry.unstaged, isNull);
  });

  test('rename di working tree terdeteksi sebelum di-stage', () async {
    await write('lama.txt', 'isi yang sama\n');
    await repo.commitAll('Awal');

    await File('${temp.path}/lama.txt').rename('${temp.path}/baru.txt');
    final status = await repo.status();

    expect(status.entries, hasLength(1));
    final entry = status.entries.single;
    expect(entry.path, 'baru.txt');
    expect(entry.oldPath, 'lama.txt');
    expect(entry.staged, isNull);
    expect(entry.unstaged, GitChangeKind.renamed);
  });

  test('changesInCommit mendeteksi rename dari isi yang sama', () async {
    await write('lama.txt', 'isi yang sama\n');
    await repo.commitAll('Awal');
    await File('${temp.path}/lama.txt').rename('${temp.path}/baru.txt');
    final commit = await repo.commitAll('Rename');

    final changes = await repo.changesInCommit(commit.hash);
    final renamed =
        changes.firstWhere((change) => change.kind == GitChangeKind.renamed);
    expect(renamed.path, 'baru.txt');
    expect(renamed.oldPath, 'lama.txt');
    expect(changes.where((change) => change.path == 'lama.txt'), isEmpty);
  });

  test('status memakai cache index tanpa melewatkan perubahan isi', () async {
    await write('a.txt', 'versi satu\n');
    await repo.commitAll('Awal');
    expect((await repo.status()).isClean, isTrue);
    expect((await repo.status()).isClean, isTrue);

    // Panjang sama supaya hanya perubahan isi/mtime yang membedakan.
    await write('a.txt', 'versi dua\n');
    final status = await repo.status();
    expect(unstagedOf(status)['a.txt'], GitChangeKind.modified);
    expect(status.staged, isEmpty);
  });

  test('aturan LFS di folder yang di-ignore tetap berlaku untuk file tracked',
      () async {
    await write('.gitignore', 'lib/\n');
    await write('lib/.gitattributes', '*.bin filter=lfs\n');
    final content = Uint8List.fromList(<int>[1, 2, 3, 4, 5, 6]);
    final file = File('${temp.path}/lib/data.bin');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(content);
    // Folder lib di-ignore, jadi file di dalamnya harus di-stage eksplisit.
    await repo.stageFile('.gitignore');
    await repo.stageFile('lib/.gitattributes');
    await repo.stageFile('lib/data.bin');
    await repo.commitStaged('LFS di folder ignored');

    expect((await repo.status()).isClean, isTrue);
    final digest = sha256.convert(content).toString();
    expect(
      utf8.decode((await repo.fileAtHead('lib/data.bin'))!),
      buildGitLfsPointerText(digest, content.length),
    );
    // Folder ignored tanpa file tracked tidak ikut memengaruhi file lain.
    await write('lain.bin', 'biasa');
    final status = await repo.status();
    expect(unstagedOf(status)['lain.bin'], GitChangeKind.added);
    expect(status.entries, hasLength(1));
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

  test('tag ringan dan beranotasi dibuat, dibaca, lalu dihapus', () async {
    await write('a.txt', 'awal\n');
    final first = await repo.commitAll('Awal');
    await write('a.txt', 'kedua\n');
    final second = await repo.commitAll('Kedua');

    final light = await repo.createTag('v1.0.0', targetHash: first.hash);
    expect(light.isAnnotated, isFalse);
    expect(light.targetHash, first.hash);
    expect(light.objectHash, first.hash);

    final annotated = await repo.createTag(
      'v1.1.0',
      targetHash: second.hash,
      message: 'Rilis 1.1\n',
    );
    expect(annotated.isAnnotated, isTrue);
    expect(annotated.targetHash, second.hash);
    expect(annotated.objectHash, isNot(second.hash));
    expect(annotated.message, 'Rilis 1.1');

    final tags = await repo.tags();
    expect(tags.map((tag) => tag.name), <String>['v1.0.0', 'v1.1.0']);
    expect(tags.last.message, 'Rilis 1.1');

    await repo.deleteTag('v1.0.0');
    expect(
      (await repo.tags()).map((tag) => tag.name),
      isNot(contains('v1.0.0')),
    );
    await expectLater(
      repo.createTag('v1.1.0'),
      throwsA(isA<GitObjectException>()),
    );
    await expectLater(
      repo.createTag('nama tag'),
      throwsA(isA<GitObjectException>()),
    );
    await expectLater(
      repo.deleteTag('tidak-ada'),
      throwsA(isA<GitObjectException>()),
    );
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
  test('checkout transisi file menjadi folder dan sebaliknya', () async {
    await write('a', 'file awal\n');
    final first = await repo.commitAll('a file');
    await File('${temp.path}/a').delete();
    await Directory('${temp.path}/a').create();
    await write('a/b', 'isi folder\n');
    final second = await repo.commitAll('a folder');

    await repo.restoreProjectFromCommit(first.hash, message: 'kembali file');
    expect(await File('${temp.path}/a').readAsString(), 'file awal\n');
    expect(await File('${temp.path}/a/b').exists(), isFalse);

    await repo.restoreProjectFromCommit(second.hash, message: 'kembali folder');
    expect(await File('${temp.path}/a/b').readAsString(), 'isi folder\n');
    expect(await FileSystemEntity.isFile('${temp.path}/a'), isFalse);
    expect((await repo.status()).isClean, isTrue);
  });

  test('checkout menolak folder berisi file lokal yang belum dilacak',
      () async {
    await write('a/b', 'isi folder\n');
    await write('.gitignore', 'a/lokal.txt\n');
    await repo.commitAll('folder');
    await repo.createBranch('folder');

    await File('${temp.path}/a/b').delete();
    await Directory('${temp.path}/a').delete();
    await write('a', 'file di main\n');
    await repo.commitAll('file');
    await repo.switchBranch('folder');
    expect(await repo.currentBranch(), 'folder');

    // File yang diabaikan di dalam folder tracked tidak boleh hilang saat
    // checkout mengganti folder itu dengan file.
    await write('a/lokal.txt', 'jangan hilang\n');
    expect((await repo.status()).isClean, isTrue);
    await expectLater(
      repo.switchBranch('main'),
      throwsA(isA<GitWorkingTreeDirty>()),
    );
    expect(await File('${temp.path}/a/lokal.txt').readAsString(),
        'jangan hilang\n');
    expect(await repo.currentBranch(), 'folder');
  });

  test('.gitignore dipakai saat staging dan file yang sudah dilacak tetap aman',
      () async {
    await write('.gitignore', '.env\n*.log\nrahasia/\n!penting.log\n');
    await write('.env', 'SECRET=1\n');
    await write('debug.log', 'x\n');
    await write('penting.log', 'simpan\n');
    await write('rahasia/token.txt', 'x\n');
    await write('lib/app.dart', 'void main() {}\n');
    final commit = await repo.commitAll('awal');
    expect(commit.hash, isNotEmpty);

    final tree = await repo.headTree();
    expect(tree.keys, containsAll(<String>['.gitignore', 'penting.log']));
    expect(tree.containsKey('.env'), isFalse);
    expect(tree.containsKey('debug.log'), isFalse);
    expect(tree.containsKey('rahasia/token.txt'), isFalse);
    expect(tree.containsKey('lib/app.dart'), isTrue);

    // File yang sudah dilacak tetap muncul meskipun kemudian diabaikan.
    await write('penting.log', 'diubah\n');
    await write('.gitignore', '.env\n*.log\nrahasia/\npenting.log\n');
    final status = await repo.status();
    expect(status.entries.map((entry) => entry.path),
        containsAll(<String>['penting.log', '.gitignore']));
    expect(
      status.entries
          .firstWhere((entry) => entry.path == 'penting.log')
          .unstaged,
      GitChangeKind.modified,
    );
  });

  test('file yang diabaikan tidak menimpa checkout branch', () async {
    await write('a.txt', 'main\n');
    await repo.commitAll('awal');
    await repo.createBranch('fitur');
    await write('.rahasia', 'tracked di fitur\n');
    await repo.stageFile('.rahasia');
    await repo.commitStaged('rahasia fitur');
    await repo.switchBranch('main');
    await write('.gitignore', '.rahasia\n');
    await write('.rahasia', 'lokal di main\n');

    await expectLater(
      repo.switchBranch('fitur'),
      throwsA(isA<GitWorkingTreeDirty>()),
    );
    expect(
        await File('${temp.path}/.rahasia').readAsString(), 'lokal di main\n');
  });

  test('symlink dan mode executable dipertahankan saat commit dan restore',
      () async {
    await write('run.sh', '#!/bin/sh\necho halo\n');
    await Process.run('chmod', <String>['755', '${temp.path}/run.sh']);
    await Link('${temp.path}/tautan').create('run.sh');
    await repo.commitAll('script dan symlink');

    expect((await repo.status()).isClean, isTrue);
    final objects = await repo.flattenTree(
      (await repo.readCommit((await repo.headCommit())!)).tree,
    );
    expect(objects.containsKey('run.sh'), isTrue);
    expect(objects.containsKey('tautan'), isTrue);

    await File('${temp.path}/run.sh').delete();
    await Link('${temp.path}/tautan').delete();
    await write('run.sh', '#!/bin/sh\necho diubah\n');
    await Process.run('chmod', <String>['644', '${temp.path}/run.sh']);
    await repo.discardWorkingFile('run.sh');
    await repo.discardWorkingFile('tautan');

    final stat = await File('${temp.path}/run.sh').stat();
    expect((stat.mode & 0x49) != 0, isTrue);
    final type = await FileSystemEntity.type(
      '${temp.path}/tautan',
      followLinks: false,
    );
    expect(type, FileSystemEntityType.link);
    expect(await Link('${temp.path}/tautan').target(), 'run.sh');
    expect((await repo.status()).isClean, isTrue);
  });

  test('objek dari pack lokal bisa dibaca setelah objek lepas dihapus',
      () async {
    await write('hello.txt', 'halo pack\n');
    final commit = await repo.commitAll('pack');
    final commitObject = await repo.readRawObject(commit.hash);
    final treeObject = await repo.readRawObject(commit.tree);
    final blobHash = (await repo.headTree())['hello.txt']!;
    final blobObject = await repo.readRawObject(blobHash);
    final pack = encodePackfile(
      <GitRawObject>[commitObject, treeObject, blobObject],
    );
    final packDir = Directory('${temp.path}/.git/objects/pack');
    await packDir.create(recursive: true);
    await File('${packDir.path}/pack-test.pack').writeAsBytes(pack);

    // Hapus semua objek lepas supaya hanya pack yang tersisa.
    final objectsDir = Directory('${temp.path}/.git/objects');
    await for (final entity in objectsDir.list(followLinks: false)) {
      if (entity is Directory && _looksLikeLooseObjectDir(entity.path)) {
        await entity.delete(recursive: true);
      }
    }
    final reopened = GitRepository(temp.path);
    final log = await reopened.log();
    expect(log.single.message, 'pack');
    expect(await reopened.status(), isA<GitStatus>());
    expect((await reopened.status()).isClean, isTrue);
    final content = await reopened.fileAtHead('hello.txt');
    expect(utf8.decode(content!), 'halo pack\n');
  });

  test('branch remote bisa diambil sebagai branch lokal', () async {
    await write('a.txt', 'main\n');
    await repo.commitAll('main');
    await repo.createBranch('fitur', checkout: true);
    await write('a.txt', 'fitur\n');
    final featureCommit = await repo.commitAll('fitur');
    await repo.switchBranch('main');
    await repo.deleteBranch('fitur', force: true);
    await repo.writeRef('refs/remotes/origin/fitur', featureCommit.hash);

    final remote = await repo.remoteBranches();
    expect(remote['fitur'], featureCommit.hash);

    await repo.checkoutRemoteBranch('fitur');
    expect(await repo.currentBranch(), 'fitur');
    expect(await File('${temp.path}/a.txt').readAsString(), 'fitur\n');
    final local = await repo.branches();
    expect(local.any((b) => b.name == 'fitur' && b.isCurrent), isTrue);

    await expectLater(
      repo.checkoutRemoteBranch('tidak-ada'),
      throwsA(
        isA<GitObjectException>().having(
          (error) => error.toString(),
          'pesan',
          contains('tidak-ada'),
        ),
      ),
    );
  });

  test('index dengan checksum rusak ditolak tanpa menyentuh file kerja',
      () async {
    await write('a.txt', 'satu\n');
    await repo.commitAll('Awal');
    final indexFile = File('${temp.path}/.git/index');
    final bytes = await indexFile.readAsBytes();
    bytes[bytes.length - 1] ^= 0xFF;
    await indexFile.writeAsBytes(bytes);

    final reopened = GitRepository(temp.path);
    await expectLater(
      reopened.status(),
      throwsA(isA<GitObjectException>()),
    );
    expect(await File('${temp.path}/a.txt').readAsString(), 'satu\n');
  });

  test('pack lokal rusak dilaporkan sebagai GitObjectException', () async {
    await write('a.txt', 'satu\n');
    final commit = await repo.commitAll('Awal');
    final commitObject = File(
      '${temp.path}/.git/objects/${commit.hash.substring(0, 2)}/'
      '${commit.hash.substring(2)}',
    );
    await commitObject.delete();
    final packDir = Directory('${temp.path}/.git/objects/pack');
    await packDir.create(recursive: true);
    await File('${packDir.path}/pack-rusak.pack').writeAsBytes(<int>[1, 2, 3]);

    final reopened = GitRepository(temp.path);
    await expectLater(
      reopened.log(),
      throwsA(isA<GitObjectException>()),
    );
  });

  test('merge branch non-overlap membuat commit dua parent', () async {
    await write('catatan.txt', 'satu\ndua\ntiga\nempat\n');
    await repo.commitAll('Awal');
    await repo.createBranch('fitur', checkout: true);
    await write('catatan.txt', 'satu\nDUA\ntiga\nempat\n');
    await write('fitur.txt', 'dari fitur\n');
    final feature = await repo.commitAll('Fitur');
    await repo.switchBranch('main');
    await write('catatan.txt', 'satu\ndua\ntiga\nEMPAT\n');
    final main = await repo.commitAll('Main');

    final result = await repo.merge(feature.hash, otherLabel: 'fitur');
    expect(result.merged, isTrue);
    expect(result.conflicted, isFalse);
    expect(result.fastForwarded, isFalse);
    expect(result.commitHash, isNotNull);
    expect(await repo.headCommit(), result.commitHash);
    expect(await repo.commitParents(result.commitHash!), <String>[
      main.hash,
      feature.hash,
    ]);
    expect(
      await File('${temp.path}/catatan.txt').readAsString(),
      'satu\nDUA\ntiga\nEMPAT\n',
    );
    expect(
      await File('${temp.path}/fitur.txt').readAsString(),
      'dari fitur\n',
    );
    expect((await repo.status()).isClean, isTrue);
    expect(await repo.mergeState(), isNull);
  });

  test('merge konflik menulis penanda, menolak commit, lalu bisa diselesaikan',
      () async {
    await write('konflik.txt', 'baris satu\nbaris dua\nbaris tiga\n');
    await repo.commitAll('Awal');
    await repo.createBranch('fitur', checkout: true);
    await write('konflik.txt', 'baris satu\nversi fitur\nbaris tiga\n');
    final feature = await repo.commitAll('Fitur');
    await repo.switchBranch('main');
    await write('konflik.txt', 'baris satu\nversi main\nbaris tiga\n');
    final main = await repo.commitAll('Main');

    final result = await repo.merge(feature.hash, otherLabel: 'fitur');
    expect(result.conflicted, isTrue);
    expect(result.merged, isFalse);
    expect(result.conflicts, <String>['konflik.txt']);
    expect(result.commitHash, isNull);
    final state = await repo.mergeState();
    expect(state, isNotNull);
    expect(state!.conflicts, <String>['konflik.txt']);
    final conflicted = await File('${temp.path}/konflik.txt').readAsString();
    expect(conflicted, contains('<<<<<<< HEAD'));
    expect(conflicted, contains('======='));
    expect(conflicted, contains('>>>>>>> fitur'));

    await expectLater(
      repo.commitStaged('Belum selesai'),
      throwsA(isA<GitMergeConflictPending>()),
    );

    await write(
      'konflik.txt',
      'baris satu\nversi gabungan\nbaris tiga\n',
    );
    await repo.stageFile('konflik.txt');
    expect((await repo.mergeState())!.conflicts, isEmpty);
    final commit = await repo.commitStaged('Gabung fitur');
    expect(await repo.commitParents(commit.hash), <String>[
      main.hash,
      feature.hash,
    ]);
    expect(await repo.mergeState(), isNull);
    expect(
      await File('${temp.path}/konflik.txt').readAsString(),
      'baris satu\nversi gabungan\nbaris tiga\n',
    );
    expect((await repo.status()).isClean, isTrue);
  });

  test('abort merge mengembalikan HEAD, file, dan index', () async {
    await write('a.txt', 'awal\n');
    await repo.commitAll('Awal');
    await repo.createBranch('fitur', checkout: true);
    await write('a.txt', 'fitur\n');
    await write('fitur.txt', 'baru dari fitur\n');
    final feature = await repo.commitAll('Fitur');
    await repo.switchBranch('main');
    await write('a.txt', 'main\n');
    await write('main.txt', 'baru dari main\n');
    final main = await repo.commitAll('Main');

    final result = await repo.merge(feature.hash, otherLabel: 'fitur');
    expect(result.conflicted, isTrue);
    expect(await File('${temp.path}/fitur.txt').exists(), isTrue);

    await repo.abortMerge();
    expect(await repo.headCommit(), main.hash);
    expect(await repo.mergeState(), isNull);
    expect(await File('${temp.path}/a.txt').readAsString(), 'main\n');
    expect(await File('${temp.path}/fitur.txt').exists(), isFalse);
    expect(await File('${temp.path}/main.txt').exists(), isTrue);
    expect((await repo.status()).isClean, isTrue);
  });

  test('konflik hapus/ubah bisa diselesaikan dengan versi remote', () async {
    await write('hapus.txt', 'awal\n');
    await repo.commitAll('Awal');
    await repo.createBranch('fitur', checkout: true);
    await write('hapus.txt', 'versi fitur\n');
    final feature = await repo.commitAll('Fitur mengubah');
    await repo.switchBranch('main');
    await File('${temp.path}/hapus.txt').delete();
    final main = await repo.commitAll('Main menghapus');

    final result = await repo.merge(feature.hash, otherLabel: 'fitur');
    expect(result.conflicted, isTrue);
    expect(result.conflicts, <String>['hapus.txt']);
    expect(
        await File('${temp.path}/hapus.txt').readAsString(), 'versi fitur\n');

    await repo.stageFile('hapus.txt');
    final commit = await repo.commitStaged('Pertahankan versi fitur');
    expect(await repo.commitParents(commit.hash), <String>[
      main.hash,
      feature.hash,
    ]);
    expect(
        await File('${temp.path}/hapus.txt').readAsString(), 'versi fitur\n');
    expect((await repo.status()).isClean, isTrue);
  });

  test('merge ditolak saat working tree punya perubahan terlacak', () async {
    await write('a.txt', 'awal\n');
    await repo.commitAll('Awal');
    await repo.createBranch('fitur', checkout: true);
    await write('a.txt', 'fitur\n');
    final feature = await repo.commitAll('Fitur');
    await repo.switchBranch('main');
    await write('a.txt', 'belum di-commit\n');
    final before = await repo.headCommit();

    await expectLater(
      repo.merge(feature.hash),
      throwsA(isA<GitWorkingTreeDirty>()),
    );
    expect(await repo.headCommit(), before);
    expect(await repo.mergeState(), isNull);
    expect(
      await File('${temp.path}/a.txt').readAsString(),
      'belum di-commit\n',
    );
  });

  test('merge yang bisa fast-forward tidak membuat commit baru', () async {
    await write('a.txt', 'awal\n');
    final base = await repo.commitAll('Awal');
    await repo.createBranch('fitur', checkout: true);
    await write('a.txt', 'fitur\n');
    final feature = await repo.commitAll('Fitur');
    await repo.switchBranch('main');

    final result = await repo.merge(feature.hash);
    expect(result.fastForwarded, isTrue);
    expect(result.merged, isFalse);
    expect(result.conflicted, isFalse);
    expect(result.commitHash, feature.hash);
    expect(await repo.headCommit(), feature.hash);
    expect(await repo.commitParents(feature.hash), <String>[base.hash]);
    expect((await repo.status()).isClean, isTrue);
  });

  test('LFS clean saat stage/commit dan status bersih dengan isi asli',
      () async {
    await write('.gitattributes', '*.bin filter=lfs\n');
    final content = Uint8List.fromList(
      List<int>.generate(300, (index) => index % 251),
    );
    final file = File('${temp.path}/data.bin');
    await file.writeAsBytes(content);
    final digest = sha256.convert(content).toString();
    final pointerBytes =
        utf8.encode(buildGitLfsPointerText(digest, content.length));
    final ref = GitLfsObjectRef(digest: digest, size: content.length);

    var status = await repo.status();
    expect(
      status.entries.map((entry) => entry.path),
      contains('data.bin'),
    );

    await repo.stageFile('.gitattributes');
    await repo.stageFile('data.bin');
    final index = await repo.indexTree();
    expect(
      (await repo.readRawObject(index['data.bin']!)).data,
      pointerBytes,
    );
    expect(await repo.lfsStore.readValid(ref), content);
    expect(await file.readAsBytes(), content);
    final stagedStatus = await repo.status();
    expect(
      stagedStatus.entries
          .singleWhere((entry) => entry.path == 'data.bin')
          .unstaged,
      isNull,
    );

    final commit = await repo.commitAll('Tambah file LFS');
    expect((await repo.fileAtHead('data.bin'))!, pointerBytes);
    expect(await file.readAsBytes(), content);
    expect((await repo.status()).isClean, isTrue);

    // Ubah isi asli: status mendeteksi perubahan lewat clean filter.
    final changed = Uint8List.fromList(List<int>.filled(100, 42));
    await file.writeAsBytes(changed);
    status = await repo.status();
    expect(status.entries.single.path, 'data.bin');
    expect(status.entries.single.staged, isNull);
    expect(status.entries.single.unstaged, GitChangeKind.modified);

    await repo.stageFile('data.bin');
    final changedDigest = sha256.convert(changed).toString();
    expect(
      await repo.lfsStore.readValid(
        GitLfsObjectRef(digest: changedDigest, size: changed.length),
      ),
      changed,
    );
    status = await repo.status();
    expect(status.entries.single.staged, GitChangeKind.modified);
    expect(status.entries.single.unstaged, isNull);

    await repo.discardWorkingFile('data.bin');
    expect(await file.readAsBytes(), changed);
    status = await repo.status();
    expect(status.entries.single.staged, GitChangeKind.modified);
    expect(status.entries.single.unstaged, isNull);

    final latest = await repo.commitStaged('Ubah file LFS');
    expect(
      (await repo.fileAtHead('data.bin'))!,
      utf8.encode(buildGitLfsPointerText(changedDigest, changed.length)),
    );
    expect(await file.readAsBytes(), changed);
    expect(await repo.headCommit(), latest.hash);
    expect(latest.hash, isNot(commit.hash));
    expect((await repo.status()).isClean, isTrue);
  });

  test('LFS clean mempertahankan pointer yang sudah kanonik', () async {
    await write('.gitattributes', '*.dat filter=lfs\n');
    final digest = 'a' * 64;
    final pointer = 'version https://git-lfs.github.com/spec/v1\r\n'
        'oid sha256:$digest\r\n'
        'size 12\r\n';
    await write('manual.dat', pointer);
    await repo.stageFile('.gitattributes');
    await repo.stageFile('manual.dat');
    final index = await repo.indexTree();
    expect(
      utf8.decode((await repo.readRawObject(index['manual.dat']!)).data),
      pointer,
    );
    expect(await repo.lfsStore.listDigests(), isEmpty);
    final status = await repo.status();
    expect(
      status.entries
          .singleWhere((entry) => entry.path == 'manual.dat')
          .unstaged,
      isNull,
    );
  });

  test('LFS attributes folder bersarang dan pengecualian filter', () async {
    await write('.gitattributes', '*.dat filter=lfs\n');
    await write(
      'assets/.gitattributes',
      '*.dat -filter\nkhusus.dat filter=lfs\n',
    );
    await write('a.dat', 'isi a\n');
    await write('assets/b.dat', 'biasa\n');
    await write('assets/khusus.dat', 'khusus\n');

    await repo.stageAll();
    final index = await repo.indexTree();
    final digestA = sha256.convert(utf8.encode('isi a\n')).toString();
    final digestKhusus = sha256.convert(utf8.encode('khusus\n')).toString();
    expect(
      utf8.decode((await repo.readRawObject(index['a.dat']!)).data),
      contains('oid sha256:$digestA'),
    );
    expect(
      utf8.decode((await repo.readRawObject(index['assets/b.dat']!)).data),
      'biasa\n',
    );
    expect(
      utf8.decode(
        (await repo.readRawObject(index['assets/khusus.dat']!)).data,
      ),
      contains('oid sha256:$digestKhusus'),
    );
    expect(
      await repo.lfsStore.listDigests(),
      <String>[digestA, digestKhusus]..sort(),
    );
    await repo.commitStaged('Atribut bersarang');
    expect((await repo.status()).isClean, isTrue);
  });

  test('restore LFS tidak menimpa editan pengguna dan checkout smudge',
      () async {
    await write('.gitattributes', '*.bin filter=lfs\n');
    final firstContent = Uint8List.fromList(utf8.encode('isi pertama\n'));
    final file = File('${temp.path}/data.bin');
    await file.writeAsBytes(firstContent);
    await repo.commitAll('Pertama');
    final firstHash = (await repo.headCommit())!;
    final firstDigest = sha256.convert(firstContent).toString();
    final firstPointer = buildGitLfsPointerText(
      firstDigest,
      firstContent.length,
    );

    // Pointer di working tree dipulihkan menjadi isi asli.
    await file.writeAsString(firstPointer);
    expect(await repo.restoreLfsObjects(), 1);
    expect(await file.readAsBytes(), firstContent);
    expect(await repo.restoreLfsObjects(), 0);
    expect(await file.readAsBytes(), firstContent);

    // Isi asli yang diedit pengguna tidak ditimpa restore LFS.
    final edited = Uint8List.fromList(utf8.encode('editan pengguna\n'));
    await file.writeAsBytes(edited);
    expect(await repo.restoreLfsObjects(), 0);
    expect(await file.readAsBytes(), edited);

    // Pointer milik objek lain juga bukan target restore.
    final otherDigest = sha256.convert(edited).toString();
    final otherPointer = buildGitLfsPointerText(otherDigest, edited.length);
    await file.writeAsString(otherPointer);
    expect(await repo.restoreLfsObjects(), 0);
    expect(await file.readAsString(), otherPointer);
    expect(
      (await repo.status()).entries.single.unstaged,
      GitChangeKind.modified,
    );

    await repo.discardWorkingFile('data.bin');
    expect(await file.readAsBytes(), firstContent);
    expect((await repo.status()).isClean, isTrue);

    await file.writeAsBytes(edited);
    await repo.restoreFile('data.bin');
    expect(await file.readAsBytes(), firstContent);
    expect((await repo.status()).isClean, isTrue);

    // Checkout branch meng-smudge objek yang tersedia.
    await repo.createBranch('fitur', checkout: true);
    final secondContent = Uint8List.fromList(utf8.encode('versi fitur\n'));
    await file.writeAsBytes(secondContent);
    await repo.commitAll('Fitur LFS');
    final secondDigest = sha256.convert(secondContent).toString();
    await repo.switchBranch('main');
    expect(await repo.headCommit(), firstHash);
    expect(await file.readAsBytes(), firstContent);
    await repo.switchBranch('fitur');
    expect(await file.readAsBytes(), secondContent);
    expect((await repo.status()).isClean, isTrue);

    // Kalau objek LFS belum ada, checkout menulis pointer dan status bersih.
    await repo.lfsStore.delete(secondDigest);
    await repo.switchBranch('main');
    await repo.switchBranch('fitur');
    expect(
      await file.readAsString(),
      buildGitLfsPointerText(secondDigest, secondContent.length),
    );
    expect((await repo.status()).isClean, isTrue);
    expect(
      await repo.restoreLfsObjects(),
      0,
      reason: 'objek belum tersedia',
    );
  });

  test('merge LFS tidak menggabung pointer sebagai teks dan menandai konflik',
      () async {
    await write('.gitattributes', '*.bin filter=lfs\n');
    final file = File('${temp.path}/data.bin');
    final baseContent = Uint8List.fromList(utf8.encode('versi dasar\n'));
    await file.writeAsBytes(baseContent);
    await repo.commitAll('Dasar');

    await repo.createBranch('fitur', checkout: true);
    final featureContent = Uint8List.fromList(utf8.encode('versi fitur\n'));
    await file.writeAsBytes(featureContent);
    final feature = await repo.commitAll('Fitur ubah LFS');

    await repo.switchBranch('main');
    final mainContent = Uint8List.fromList(utf8.encode('versi main\n'));
    await file.writeAsBytes(mainContent);
    final mainCommit = await repo.commitAll('Main ubah LFS');

    final result = await repo.merge(feature.hash, otherLabel: 'fitur');
    expect(result.conflicted, isTrue);
    expect(result.merged, isFalse);
    expect(result.commitHash, isNull);
    expect(result.conflicts, <String>['data.bin']);
    final state = await repo.mergeState();
    expect(state, isNotNull);
    expect(state!.conflicts, <String>['data.bin']);
    // Working tree mempertahankan isi lokal, bukan penanda konflik teks.
    final conflicted = await file.readAsString();
    expect(conflicted, isNot(contains('<<<<<<<')));
    expect(conflicted, isNot(contains('>>>>>>>')));
    expect(await file.readAsBytes(), mainContent);
    final index = await repo.indexTree();
    final mainDigest = sha256.convert(mainContent).toString();
    expect(
      utf8.decode((await repo.readRawObject(index['data.bin']!)).data),
      buildGitLfsPointerText(mainDigest, mainContent.length),
    );

    // Pilih versi remote secara manual lalu selesaikan merge.
    await file.writeAsBytes(featureContent);
    await repo.stageFile('data.bin');
    expect((await repo.mergeState())!.conflicts, isEmpty);
    final mergeCommit = await repo.commitStaged('Pilih versi fitur');
    expect(await repo.commitParents(mergeCommit.hash), <String>[
      mainCommit.hash,
      feature.hash,
    ]);
    final featureDigest = sha256.convert(featureContent).toString();
    expect(
      await repo.fileAtHead('data.bin'),
      utf8.encode(buildGitLfsPointerText(featureDigest, featureContent.length)),
    );
    expect(await repo.mergeState(), isNull);
    expect(await file.readAsBytes(), featureContent);
    expect((await repo.status()).isClean, isTrue);
  });

  test('merge LFS yang tidak konflik meng-smudge versi remote', () async {
    await write('.gitattributes', '*.bin filter=lfs\n');
    final file = File('${temp.path}/data.bin');
    final baseContent = Uint8List.fromList(utf8.encode('dasar\n'));
    await file.writeAsBytes(baseContent);
    await repo.commitAll('Dasar');

    await repo.createBranch('fitur', checkout: true);
    final remoteContent = Uint8List.fromList(utf8.encode('remot\n'));
    await file.writeAsBytes(remoteContent);
    final feature = await repo.commitAll('Remote ubah LFS');

    await repo.switchBranch('main');
    await write('catatan.txt', 'lokal\n');
    final main = await repo.commitAll('Lokal tambah catatan');

    final result = await repo.merge(feature.hash, otherLabel: 'fitur');
    expect(result.conflicted, isFalse);
    expect(result.merged, isTrue);
    expect(result.commitHash, isNotNull);
    expect(await repo.commitParents(result.commitHash!), <String>[
      main.hash,
      feature.hash,
    ]);
    expect(await file.readAsBytes(), remoteContent);
    expect(
      await File('${temp.path}/catatan.txt').readAsString(),
      'lokal\n',
    );
    expect((await repo.status()).isClean, isTrue);
  });

  test('stash menyimpan perubahan ter-stage dan working tree lalu pop',
      () async {
    await write('a.txt', 'awal\n');
    await write('b.txt', 'hapus aku\n');
    await repo.commitAll('Awal');

    await write('a.txt', 'awal\nubah\n');
    await write('baru.txt', 'file baru\n');
    await repo.stageFile('baru.txt');
    await File('${temp.path}/b.txt').delete();

    final created = await repo.createStash(message: 'simpan dulu');
    expect(created.message, 'On main: simpan dulu');
    expect((await repo.status()).isClean, isTrue);
    expect(await File('${temp.path}/baru.txt').exists(), isFalse);
    expect(await File('${temp.path}/b.txt').readAsString(), 'hapus aku\n');

    final list = await repo.stashList();
    expect(list, hasLength(1));
    expect(list.single.message, 'On main: simpan dulu');
    expect(list.single.branch, 'main');

    await repo.applyStash(0);
    expect(await File('${temp.path}/a.txt').readAsString(), 'awal\nubah\n');
    expect(await File('${temp.path}/baru.txt').readAsString(), 'file baru\n');
    expect(await File('${temp.path}/b.txt').exists(), isFalse);
    final applied = await repo.status();
    expect(stagedOf(applied)['baru.txt'], GitChangeKind.added);
    expect(unstagedOf(applied)['a.txt'], GitChangeKind.modified);
    expect(await repo.stashList(), hasLength(1));

    // Simpan hasil apply dulu supaya working tree bersih, lalu pop stash.
    await repo.stageAll();
    await repo.commitStaged('Simpan hasil apply');
    await repo.popStash(0);
    expect(await repo.stashList(), isEmpty);
    expect(await File('${temp.path}/a.txt').readAsString(), 'awal\nubah\n');
    expect(await File('${temp.path}/b.txt').exists(), isFalse);
  });

  test('stash hanya menghapus untracked bila diminta', () async {
    await write('a.txt', 'awal\n');
    await repo.commitAll('Awal');
    await write('catatan.txt', 'belum dilacak\n');

    // Hanya untracked, tanpa includeUntracked: tidak ada yang di-stash.
    await expectLater(
      repo.createStash(),
      throwsA(isA<GitObjectException>()),
    );

    final created = await repo.createStash(includeUntracked: true);
    expect(created.message, contains('WIP on main:'));
    expect(await File('${temp.path}/catatan.txt').exists(), isFalse);
    expect((await repo.status()).isClean, isTrue);

    await repo.applyStash(0);
    expect(
      await File('${temp.path}/catatan.txt').readAsString(),
      'belum dilacak\n',
    );
    final restored = await repo.status();
    expect(restored.untracked.map((entry) => entry.path), <String>[
      'catatan.txt',
    ]);
    expect(restored.staged, isEmpty);
    expect(restored.unstaged, isEmpty);

    await repo.dropStash(0);
    expect(await repo.stashList(), isEmpty);
    expect((await repo.status()).isClean, isFalse);
  });

  test('stash mempertahankan isi asli file Git LFS', () async {
    await write('.gitattributes', '*.bin filter=lfs\n');
    final content = Uint8List.fromList(<int>[7, 8, 9, 10]);
    await File('${temp.path}/data.bin').writeAsBytes(content);
    await repo.commitAll('Data LFS');

    final changed = Uint8List.fromList(<int>[1, 2, 3, 4, 5]);
    await File('${temp.path}/data.bin').writeAsBytes(changed);
    await repo.createStash();
    expect(await File('${temp.path}/data.bin').readAsBytes(), content);

    await repo.applyStash(0);
    expect(await File('${temp.path}/data.bin').readAsBytes(), changed);
    expect(await repo.lfsTrackedPaths(), <String>['data.bin']);
  });

  test('prune menghapus objek LFS yang tidak dirujuk lagi', () async {
    await write('.gitattributes', '*.bin filter=lfs\n');
    final kept = Uint8List.fromList(<int>[1, 1, 1, 1]);
    await File('${temp.path}/tetap.bin').writeAsBytes(kept);
    await repo.commitAll('Simpan LFS');

    final orphan = Uint8List.fromList(<int>[2, 2, 2, 2]);
    await File('${temp.path}/sementara.bin').writeAsBytes(orphan);
    await repo.stageFile('sementara.bin');
    await repo.unstageFile('sementara.bin');
    await File('${temp.path}/sementara.bin').delete();

    final storeDir = Directory('${temp.path}/.git/lfs/objects');
    final before = await storeDir
        .list(recursive: true)
        .where((entity) => entity is File)
        .length;
    expect(before, 2);

    final result = await repo.pruneLfsObjects();
    expect(result.removed, 1);
    expect(result.bytesFreed, 4);
    expect(result.kept, 1);
    final after = await storeDir
        .list(recursive: true)
        .where((entity) => entity is File)
        .length;
    expect(after, 1);

    // Objek yang masih dirujuk HEAD tetap bisa dipakai untuk checkout.
    await File('${temp.path}/tetap.bin').delete();
    await repo.restoreFile('tetap.bin');
    expect(await File('${temp.path}/tetap.bin').readAsBytes(), kept);
  });

  test('logGraph memuat merge dan branch samping dengan semua induk', () async {
    await write('a.txt', 'awal\n');
    await repo.commitAll('Awal');
    await repo.createBranch('fitur', checkout: true);
    await write('fitur.txt', 'fitur\n');
    final feature = await repo.commitAll('Fitur');
    await repo.switchBranch('main');
    await write('main.txt', 'main\n');
    final mainCommit = await repo.commitAll('Main');
    final merged = await repo.merge(feature.hash, otherLabel: 'fitur');

    final graph = await repo.logGraph();
    final hashes = graph.map((commit) => commit.hash).toList();
    expect(hashes, contains(merged.commitHash));
    expect(hashes, contains(feature.hash));
    expect(hashes, contains(mainCommit.hash));
    final mergeCommit =
        graph.firstWhere((commit) => commit.hash == merged.commitHash);
    expect(mergeCommit.parents, <String>[mainCommit.hash, feature.hash]);
  });

  test('exception Git mengisi placeholder argumen', () {
    const error = GitObjectException(
      'Objek {hash} tidak ditemukan',
      <String, Object?>{'hash': 'abc'},
    );
    expect(error.toString(), 'Objek abc tidak ditemukan');
    const dirty = GitWorkingTreeDirty(
      'File "{path}" belum dilacak dan akan tertimpa checkout',
      <String, Object?>{'path': 'a.txt'},
    );
    expect(dirty.toString(),
        'File "a.txt" belum dilacak dan akan tertimpa checkout');
  });
}
