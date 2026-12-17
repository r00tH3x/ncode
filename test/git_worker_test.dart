import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/git_repository.dart';
import 'package:ncode/services/git_worker.dart';

void main() {
  late Directory temp;
  late String root;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('ncode_git_worker_');
    root = temp.path;
    final repo = GitRepository(root);
    await repo.init();
  });

  tearDown(() async {
    if (await temp.exists()) {
      await temp.delete(recursive: true);
    }
  });

  test('operasi lokal lewat isolate bisa mengembalikan model', () async {
    await File('$root/catatan.txt').writeAsString('halo\n');

    final before = await GitWorker.status(root);
    expect(before.entries.any((entry) => entry.path == 'catatan.txt'), isTrue);

    await GitWorker.stageFile(root, 'catatan.txt');
    final staged = await GitWorker.status(root);
    expect(
      staged.staged.any((entry) => entry.path == 'catatan.txt'),
      isTrue,
    );

    final commit = await GitWorker.commitStaged(root, 'tambah catatan');
    expect(commit.message, 'tambah catatan');

    final log = await GitWorker.log(root, limit: 5);
    expect(log.first.hash, commit.hash);
    expect(log.first.message, 'tambah catatan');

    final branches = await GitWorker.branches(root);
    expect(branches.map((branch) => branch.name), contains('main'));
  });

  test('identitas, branch, dan restore berjalan di isolate', () async {
    await GitWorker.setUser(root, 'Ncode Test', 'test@example.com');
    final user = await GitWorker.user(root);
    expect(user.name, 'Ncode Test');
    expect(user.email, 'test@example.com');

    await File('$root/awal.txt').writeAsString('awal\n');
    await GitWorker.stageAll(root);
    await GitWorker.commitStaged(root, 'commit awal');

    await GitWorker.createBranch(root, 'fitur', checkout: true);
    expect(
      (await GitWorker.branches(root)).any(
        (branch) => branch.isCurrent && branch.name == 'fitur',
      ),
      isTrue,
    );

    await File('$root/a.txt').writeAsString('awal\n');
    await GitWorker.stageAll(root);
    await GitWorker.commitStaged(root, 'commit fitur');

    await GitWorker.switchBranch(root, 'main');
    await GitWorker.deleteBranch(root, 'fitur', force: true);
    expect(
      (await GitWorker.branches(root)).any((branch) => branch.name == 'fitur'),
      isFalse,
    );

    await File('$root/b.txt').writeAsString('utama\n');
    await GitWorker.stageAll(root);
    final mainCommit = await GitWorker.commitStaged(root, 'commit main');

    await File('$root/b.txt').writeAsString('berubah\n');
    await GitWorker.stageAll(root);
    await GitWorker.commitStaged(root, 'ubah b');

    final restored =
        await GitWorker.restoreProjectFromCommit(root, mainCommit.hash);
    expect(restored.message, startsWith('Pulihkan ke'));
    expect(await File('$root/b.txt').readAsString(), 'utama\n');

    final tag = await GitWorker.createTag(
      root,
      'v1.0.0',
      message: 'rilis pertama',
    );
    expect(tag.isAnnotated, isTrue);
    final tags = await GitWorker.tags(root);
    expect(tags.map((item) => item.name), contains('v1.0.0'));
    await GitWorker.deleteTag(root, 'v1.0.0');
    expect(await GitWorker.tags(root), isEmpty);
  });
}
