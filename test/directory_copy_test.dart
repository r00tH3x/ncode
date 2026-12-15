import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/directory_copy.dart';

void main() {
  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('ncode_copy_');
  });

  tearDown(() async {
    if (await temp.exists()) {
      await temp.delete(recursive: true);
    }
  });

  test('menyalin isi folder secara rekursif', () async {
    final source = Directory('${temp.path}/src');
    final target = Directory('${temp.path}/dst');
    await Directory('${source.path}/lib').create(recursive: true);
    await File('${source.path}/README.md').writeAsString('halo');
    await File('${source.path}/.gitignore').writeAsString('build/');
    await File('${source.path}/lib/main.dart').writeAsString('void main() {}');

    final count = await copyDirectoryContents(source, target);

    expect(count, 3);
    expect(await File('${target.path}/README.md').readAsString(), 'halo');
    expect(await File('${target.path}/.gitignore').readAsString(), 'build/');
    expect(
      await File('${target.path}/lib/main.dart').readAsString(),
      'void main() {}',
    );
  });

  test('melewati folder dan file yang diabaikan', () async {
    final source = Directory('${temp.path}/src');
    final target = Directory('${temp.path}/dst');
    await Directory('${source.path}/node_modules/pkg').create(recursive: true);
    await Directory('${source.path}/.git').create(recursive: true);
    await File('${source.path}/node_modules/pkg/index.js').writeAsString('x');
    await File('${source.path}/.git/HEAD').writeAsString('ref: main');
    await File('${source.path}/app.js').writeAsString('console.log(1)');

    final count = await copyDirectoryContents(
      source,
      target,
      ignoredNames: <String>{'node_modules', '.git'},
    );

    expect(count, 1);
    expect(await File('${target.path}/app.js').exists(), isTrue);
    expect(await Directory('${target.path}/node_modules').exists(), isFalse);
    expect(await Directory('${target.path}/.git').exists(), isFalse);
  });

  test('target dibuat otomatis dan folder kosong aman', () async {
    final source = Directory('${temp.path}/kosong');
    final target = Directory('${temp.path}/baru/dalam');
    await source.create(recursive: true);

    final count = await copyDirectoryContents(source, target);

    expect(count, 0);
    expect(await target.exists(), isTrue);
  });
}
