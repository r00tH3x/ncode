import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/large_file_splice.dart';

void main() {
  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('ncode_splice_');
  });

  tearDown(() async {
    await temp.delete(recursive: true);
  });

  Future<File> write(String name, String content) async {
    final file = File('${temp.path}/$name');
    await file.writeAsString(content);
    return file;
  }

  group('spliceLargeFile', () {
    test('mengganti satu rentang di tengah', () async {
      final file = await write('a.txt', 'awal-tengah-akhir');
      await spliceLargeFile(file.path, 5, 11, 'TENGAH');
      expect(await file.readAsString(), 'awal-TENGAH-akhir');
    });

    test('mengganti dengan teks lebih panjang', () async {
      final file = await write('b.txt', 'abc');
      await spliceLargeFile(file.path, 1, 2, 'PANJANG');
      expect(await file.readAsString(), 'aPANJANGc');
    });

    test('menghapus rentang', () async {
      final file = await write('c.txt', 'simpan ini');
      await spliceLargeFile(file.path, 6, 10, '');
      expect(await file.readAsString(), 'simpan');
    });

    test('menyisipkan di awal file', () async {
      final file = await write('d.txt', 'isi');
      await spliceLargeFile(file.path, 0, 0, 'awal-');
      expect(await file.readAsString(), 'awal-isi');
    });

    test('menyisipkan di akhir file', () async {
      final file = await write('e.txt', 'isi');
      final length = await file.length();
      await spliceLargeFile(file.path, length, length, '-akhir');
      expect(await file.readAsString(), 'isi-akhir');
    });

    test('menyisipkan di tengah file', () async {
      final file = await write('f.txt', 'kanan-kiri');
      await spliceLargeFile(file.path, 6, 6, 'TENGAH-');
      expect(await file.readAsString(), 'kanan-TENGAH-kiri');
    });

    test('teks multibyte aman', () async {
      final file = await write('g.txt', 'halo dunia');
      await spliceLargeFile(file.path, 5, 10, '🌏 dunia');
      expect(await file.readAsString(), 'halo 🌏 dunia');
    });

    test('byte non-UTF8 di luar rentang tidak berubah', () async {
      final file = File('${temp.path}/h.bin');
      final bytes = <int>[
        0xFF,
        0xFE,
        ...utf8.encode('tengah'),
        0x00,
        0x80,
      ];
      await file.writeAsBytes(bytes);
      await spliceLargeFile(file.path, 2, 8, 'BARU');
      expect(
        await file.readAsBytes(),
        <int>[0xFF, 0xFE, ...utf8.encode('BARU'), 0x00, 0x80],
      );
    });

    test('rentang di luar file ditolak', () async {
      final file = await write('i.txt', 'abc');
      await expectLater(
        spliceLargeFile(file.path, 0, 4, 'x'),
        throwsRangeError,
      );
      await expectLater(
        spliceLargeFile(file.path, 2, 1, 'x'),
        throwsRangeError,
      );
      await expectLater(
        spliceLargeFile(file.path, -1, 0, 'x'),
        throwsRangeError,
      );
      expect(await file.readAsString(), 'abc');
    });

    test('tidak meninggalkan file sementara', () async {
      final file = await write('j.txt', 'awal akhir');
      await spliceLargeFile(file.path, 5, 10, 'tengah');
      expect(await File('${file.path}.ncode-tmp').exists(), isFalse);
      expect(await File('${file.path}.ncode-bak').exists(), isFalse);
      expect(await file.readAsString(), 'awal tengah');
    });
  });
}
