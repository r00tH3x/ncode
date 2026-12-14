import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/project_replace.dart';

void main() {
  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('ncode_project_replace_');
  });

  tearDown(() async {
    await temp.delete(recursive: true);
  });

  Future<File> write(String name, String content) async {
    final file = File('${temp.path}/$name');
    await file.writeAsString(content);
    return file;
  }

  group('replaceInFiles', () {
    test('mengganti teks di beberapa file dan menghitung totalnya', () async {
      final a = await write('a.txt', 'halo dunia\nhalo lagi\n');
      final b = await write('b.txt', 'tidak ada\n');

      final result = await replaceInFiles(
        <String>[a.path, b.path],
        'halo',
        'hai',
      );

      expect(result.replacements, 2);
      expect(result.filesChanged, 1);
      expect(result.changedPaths, <String>[a.path]);
      expect(result.hasFailures, isFalse);
      expect(await a.readAsString(), 'hai dunia\nhai lagi\n');
      expect(await b.readAsString(), 'tidak ada\n');
    });

    test('abai huruf besar/kecil kalau diminta', () async {
      final file = await write('c.txt', 'Halo HALO halo');

      final result = await replaceInFiles(
        <String>[file.path],
        'halo',
        'hai',
        caseSensitive: false,
      );

      expect(result.replacements, 3);
      expect(await file.readAsString(), 'hai hai hai');
    });

    test('path duplikat hanya diproses sekali', () async {
      final file = await write('d.txt', 'x x');

      final result = await replaceInFiles(
        <String>[file.path, file.path, file.path],
        'x',
        'y',
      );

      expect(result.replacements, 2);
      expect(result.filesChanged, 1);
      expect(await file.readAsString(), 'y y');
    });

    test('file yang hilang dicatat sebagai kegagalan', () async {
      final good = await write('e.txt', 'isi');
      final missing = '${temp.path}/tidak-ada.txt';

      final result = await replaceInFiles(
        <String>[good.path, missing],
        'isi',
        'baru',
      );

      expect(result.replacements, 1);
      expect(result.filesChanged, 1);
      expect(result.failures.length, 1);
      expect(result.failures.first.path, missing);
      expect(await good.readAsString(), 'baru');
    });

    test('kata kunci kosong ditolak', () async {
      final file = await write('f.txt', 'isi');
      await expectLater(
        replaceInFiles(<String>[file.path], '', 'x'),
        throwsArgumentError,
      );
      expect(await file.readAsString(), 'isi');
    });

    test('tanpa kecocokan tidak mengubah file', () async {
      final file = await write('g.txt', 'isi tetap');
      final result = await replaceInFiles(<String>[file.path], 'tidak', 'x');
      expect(result.replacements, 0);
      expect(result.filesChanged, 0);
      expect(await file.readAsString(), 'isi tetap');
    });
  });
}
