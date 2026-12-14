import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/large_file_replace.dart';

void main() {
  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('ncode_replace_');
  });

  tearDown(() async {
    await temp.delete(recursive: true);
  });

  Future<File> write(String name, String content) async {
    final file = File('${temp.path}/$name');
    await file.writeAsString(content);
    return file;
  }

  group('replaceInLargeFile', () {
    test('mengganti semua kemunculan', () async {
      final file = await write(
        'a.txt',
        'halo dunia\nhalo semesta\nHALO\n',
      );
      final result = await replaceInLargeFile(file.path, 'halo', 'hai');
      expect(result.replacements, 2);
      expect(
        await file.readAsString(),
        'hai dunia\nhai semesta\nHALO\n',
      );
    });

    test('tanpa peduli huruf besar/kecil (ASCII)', () async {
      final file = await write('b.txt', 'Halo halo HALO');
      final result = await replaceInLargeFile(
        file.path,
        'halo',
        'hai',
        caseSensitive: false,
      );
      expect(result.replacements, 3);
      expect(await file.readAsString(), 'hai hai hai');
    });

    test('kecocokan yang melewati batas potongan tetap terdeteksi', () async {
      final content = '${'a' * 4094}NEEDLE${'b' * 200}';
      final file = await write('c.txt', content);
      final result = await replaceInLargeFile(
        file.path,
        'NEEDLE',
        'DIGANTI',
        chunkSize: 4096,
      );
      expect(result.replacements, 1);
      final text = await file.readAsString();
      expect(text.contains('NEEDLE'), isFalse);
      expect(text.contains('DIGANTI'), isTrue);
      expect(text.length, content.length - 6 + 7);
    });

    test('beberapa kecocokan di banyak potongan', () async {
      final buffer = StringBuffer();
      for (var i = 0; i < 400; i++) {
        buffer.writeln('baris $i: MARKER');
      }
      final file = await write('d.txt', buffer.toString());
      final result = await replaceInLargeFile(
        file.path,
        'MARKER',
        'X',
        chunkSize: 4096,
      );
      expect(result.replacements, 400);
      final text = await file.readAsString();
      expect('MARKER'.allMatches(text), isEmpty);
      expect('baris 399: X'.allMatches(text).length, 1);
    });

    test('kata kunci lebih panjang dari ukuran potongan', () async {
      final needle = 'y' * 5000;
      final content = '${'x' * 6000}$needle${'x' * 6000}';
      final file = await write('e.txt', content);
      final result = await replaceInLargeFile(
        file.path,
        needle,
        'pendek',
        chunkSize: 4096,
      );
      expect(result.replacements, 1);
      final text = await file.readAsString();
      expect(text.length, 12000 + 'pendek'.length);
    });

    test('batas jumlah penggantian dihormati', () async {
      final file = await write('f.txt', List.filled(10, 'abc').join('-'));
      final result = await replaceInLargeFile(
        file.path,
        'abc',
        'z',
        maxReplacements: 3,
      );
      expect(result.replacements, 3);
      expect(await file.readAsString(), 'z-z-z-abc-abc-abc-abc-abc-abc-abc');
    });

    test('byte non-UTF8 di luar kata kunci tidak berubah', () async {
      final file = File('${temp.path}/g.bin');
      final bytes = <int>[
        0xFF,
        0xFE,
        ...utf8.encode('hello'),
        0x00,
        0x80,
      ];
      await file.writeAsBytes(bytes);
      final result = await replaceInLargeFile(file.path, 'hello', 'hai');
      expect(result.replacements, 1);
      final after = await file.readAsBytes();
      expect(after, <int>[0xFF, 0xFE, ...utf8.encode('hai'), 0x00, 0x80]);
    });

    test('tanpa kecocokan file tidak diubah dan tidak ada file sementara',
        () async {
      final file = await write('h.txt', 'isi tetap');
      final before = await file.readAsBytes();
      final result = await replaceInLargeFile(file.path, 'tidak-ada', 'x');
      expect(result.replacements, 0);
      expect(await file.readAsBytes(), before);
      expect(await File('${file.path}.ncode-tmp').exists(), isFalse);
      expect(await File('${file.path}.ncode-bak').exists(), isFalse);
    });

    test('penggantian dengan teks lebih pendek/panjang', () async {
      final file = await write('i.txt', 'awal-panjang-akhir');
      await replaceInLargeFile(file.path, 'panjang', 'p');
      expect(await file.readAsString(), 'awal-p-akhir');
      await replaceInLargeFile(file.path, 'p', 'sangat-panjang');
      expect(await file.readAsString(), 'awal-sangat-panjang-akhir');
    });

    test('kata kunci kosong ditolak', () async {
      final file = await write('j.txt', 'isi');
      await expectLater(
        replaceInLargeFile(file.path, '', 'x'),
        throwsArgumentError,
      );
      expect(await file.readAsString(), 'isi');
    });

    test('file besar 3 MB tetap utuh di luar penggantian', () async {
      final buffer = StringBuffer();
      for (var i = 0; i < 120000; i++) {
        buffer.writeln('baris ${i.toString().padLeft(6, '0')} data');
      }
      final content = buffer.toString();
      final file = await write('k.txt', content);
      final result = await replaceInLargeFile(
        file.path,
        'data',
        'DATA',
        chunkSize: 64 * 1024,
      );
      expect(result.replacements, 120000);
      final text = await file.readAsString();
      expect(text.length, content.length);
      expect(text.startsWith('baris 000000 DATA'), isTrue);
      expect(text.endsWith('baris 119999 DATA\n'), isTrue);
    });
  });
}
