import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/zip_export.dart';

void main() {
  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('ncode_zip_');
  });

  tearDown(() async {
    if (await temp.exists()) {
      await temp.delete(recursive: true);
    }
  });

  Future<Directory> makeProject() async {
    final root = Directory('${temp.path}/proyek');
    await Directory('${root.path}/lib').create(recursive: true);
    await File('${root.path}/main.dart').writeAsString('void main() {}');
    await File('${root.path}/lib/util.dart').writeAsString('int x = 1;');
    await Directory('${root.path}/.git').create();
    await File('${root.path}/.git/config').writeAsString('rahasia');
    await Directory('${root.path}/build').create();
    await File('${root.path}/build/app.apk').writeAsBytes(<int>[1, 2, 3]);
    return root;
  }

  Archive readArchive(String path) {
    return ZipDecoder().decodeBytes(File(path).readAsBytesSync());
  }

  List<String> fileNames(Archive archive) {
    final names = archive.files
        .where((file) => file.isFile)
        .map((file) => file.name)
        .toList();
    names.sort();
    return names;
  }

  String contentOf(Archive archive, String name) {
    final file = archive.files.firstWhere((entry) => entry.name == name);
    return utf8.decode(file.content as List<int>);
  }

  group('createZipArchive', () {
    test('membuat ZIP berisi file proyek dan melewati folder terabaikan',
        () async {
      final root = await makeProject();
      final output = '${temp.path}/hasil.zip';

      final result = await createZipArchive(
        rootPath: root.path,
        outputPath: output,
      );

      expect(result.fileCount, 2);
      expect(result.totalBytes, greaterThan(0));
      expect(result.archiveBytes, greaterThan(0));
      expect(await File(output).exists(), isTrue);

      final archive = readArchive(output);
      expect(fileNames(archive), <String>['lib/util.dart', 'main.dart']);
      expect(contentOf(archive, 'main.dart'), 'void main() {}');
      expect(contentOf(archive, 'lib/util.dart'), 'int x = 1;');
    });

    test('melaporkan progres pemindaian sampai selesai', () async {
      final root = await makeProject();
      final output = '${temp.path}/progres.zip';
      final progress = <ZipExportProgress>[];

      await createZipArchive(
        rootPath: root.path,
        outputPath: output,
        onProgress: progress.add,
      );

      expect(progress.first.phase, ZipExportPhase.scanning);
      expect(progress.last.phase, ZipExportPhase.finishing);
      expect(progress.last.fraction, 1);
      final compressing = progress
          .where((item) => item.phase == ZipExportPhase.compressing)
          .toList();
      expect(compressing, isNotEmpty);
      expect(compressing.last.filesDone, 2);
      expect(compressing.last.totalFiles, 2);
      expect(compressing.last.totalBytes, greaterThan(0));
      expect(compressing.last.currentFile, isNotEmpty);
    });

    test('membatalkan ekspor dan tidak meninggalkan file setengah jadi',
        () async {
      final root = await makeProject();
      final output = '${temp.path}/batal.zip';

      await expectLater(
        createZipArchive(
          rootPath: root.path,
          outputPath: output,
          isCancelled: () => true,
        ),
        throwsA(isA<ZipExportCancelled>()),
      );

      expect(await File(output).exists(), isFalse);
    });

    test('folder kosong menghasilkan ZIP kosong yang sah', () async {
      final root = Directory('${temp.path}/kosong');
      await root.create(recursive: true);
      final output = '${temp.path}/kosong.zip';

      final result = await createZipArchive(
        rootPath: root.path,
        outputPath: output,
      );

      expect(result.fileCount, 0);
      expect(readArchive(output).files, isEmpty);
    });

    test('folder proyek yang hilang ditolak', () async {
      await expectLater(
        createZipArchive(
          rootPath: '${temp.path}/tidak-ada',
          outputPath: '${temp.path}/x.zip',
        ),
        throwsA(isA<ZipExportException>()),
      );
    });
  });

  group('startZipExport', () {
    test('berjalan di isolate, memberi progres, dan menghasilkan ZIP',
        () async {
      final root = await makeProject();
      final output = '${temp.path}/isolate.zip';

      final task = await startZipExport(
        rootPath: root.path,
        outputPath: output,
      );
      final progress = <ZipExportProgress>[];
      final subscription = task.progress.listen(progress.add);
      final result = await task.result;
      await subscription.cancel();

      expect(result.fileCount, 2);
      expect(await File(output).exists(), isTrue);
      expect(fileNames(readArchive(output)), <String>[
        'lib/util.dart',
        'main.dart',
      ]);
      expect(
        progress.any((item) => item.phase == ZipExportPhase.compressing),
        isTrue,
      );
    });
  });
}
