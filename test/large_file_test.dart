import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/large_file.dart';
import 'package:ncode/services/large_file_service.dart';

void main() {
  group('chunkText', () {
    test('file pendek dibaca utuh', () {
      final bytes = Uint8List.fromList(utf8.encode('aaa\nbbb\nccc\n'));
      final chunk = chunkText(bytes, 0, bytes.length);
      expect(chunk.text, 'aaa\nbbb\nccc\n');
      expect(chunk.start, 0);
      expect(chunk.next, bytes.length);
      expect(chunk.truncated, isFalse);
    });

    test('halaman dipotong di newline terakhir', () {
      final bytes = Uint8List.fromList(utf8.encode('aaa\nbbb\nccc'));
      final chunk = chunkText(bytes, 0, 20);
      expect(chunk.text, 'aaa\nbbb');
      expect(chunk.next, 8);
      expect(chunk.truncated, isTrue);
    });

    test('halaman lanjutan mulai di awal baris', () {
      final bytes = Uint8List.fromList(utf8.encode('bbb\nccc\n'));
      final chunk = chunkText(bytes, 4, 20);
      expect(chunk.text, 'ccc');
      expect(chunk.start, 8);
      expect(chunk.next, 12);
    });

    test('baris raksasa tanpa newline tetap ditampilkan', () {
      final bytes = Uint8List.fromList(utf8.encode('x' * 50));
      final chunk = chunkText(bytes, 10, 100);
      expect(chunk.text.length, 50);
      expect(chunk.start, 10);
      expect(chunk.next, 60);
    });

    test('UTF-8 multibyte tidak rusak di batas halaman', () {
      const text = 'ééé\nñññ\n漢字\n';
      final bytes = Uint8List.fromList(utf8.encode(text));
      final chunk = chunkText(bytes, 0, bytes.length);
      expect(chunk.text, text);
    });
  });

  group('formatByteSize', () {
    test('satuan dasar', () {
      expect(formatByteSize(0), '0 B');
      expect(formatByteSize(1023), '1023 B');
      expect(formatByteSize(1536), '1,5 KB');
      expect(formatByteSize(63 * 1024 * 1024), '63,0 MB');
    });
  });

  group('highlightRanges', () {
    test('mencari semua kemunculan tanpa peduli huruf', () {
      expect(highlightRanges('Halo halo HALO', 'halo'), [
        (0, 4),
        (5, 9),
        (10, 14),
      ]);
    });

    test('kata kosong tidak menghasilkan rentang', () {
      expect(highlightRanges('apapun', ''), isEmpty);
    });
  });

  group('searchLargeFileSync', () {
    late Directory temp;

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('ncode_large_');
    });

    tearDown(() async {
      await temp.delete(recursive: true);
    });

    test('menemukan baris dan offset yang benar', () async {
      final file = File('${temp.path}/log.txt');
      await file.writeAsString(
        'baris awal\nERROR: gagal satu\ntengah\nERROR: gagal dua\n',
      );

      final result = searchLargeFileSync(file.path, 'error: gagal');
      expect(result.matches.length, 2);
      expect(result.matches.first.line, 'ERROR: gagal satu');
      final firstOffset = result.matches.first.offset;
      expect(
        utf8.decode(
          (await file.readAsBytes()).sublist(firstOffset, firstOffset + 5),
        ),
        'ERROR',
      );
    });

    test('case sensitive dihormati', () async {
      final file = File('${temp.path}/a.txt');
      await file.writeAsString('Error\nerror\n');
      final result = searchLargeFileSync(
        file.path,
        'Error',
        caseSensitive: true,
      );
      expect(result.matches.length, 1);
    });

    test('batas hasil dihormati', () async {
      final file = File('${temp.path}/b.txt');
      await file.writeAsString(List.filled(20, 'temukan aku').join('\n'));
      final result = searchLargeFileSync(file.path, 'temukan', limit: 5);
      expect(result.matches.length, 5);
      expect(result.limitReached, isTrue);
    });
  });
}
