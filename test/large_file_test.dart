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

    test('halaman berhenti tepat di awal baris berikutnya', () {
      final all = Uint8List.fromList(utf8.encode('bbb\nccc\nddd'));
      final chunk = chunkText(Uint8List.sublistView(all, 4), 4, 100);
      expect(chunk.text, 'ccc');
      expect(chunk.start, 4);
      expect(chunk.next, 8);
      expect(chunk.alignedEnd, isTrue);
    });

    test('offset di tengah baris dibulatkan ke baris berikutnya', () {
      final all = Uint8List.fromList(utf8.encode('bb\nccc\nddd'));
      final chunk = chunkText(
        Uint8List.sublistView(all, 1),
        1,
        100,
        skipPartialFirstLine: true,
      );
      expect(chunk.text, 'ccc');
      expect(chunk.start, 3);
      expect(chunk.next, 7);
    });

    test('baris raksasa tanpa newline tetap ditampilkan', () {
      final bytes = Uint8List.fromList(utf8.encode('x' * 50));
      final chunk = chunkText(bytes, 10, 100);
      expect(chunk.text.length, 50);
      expect(chunk.start, 10);
      expect(chunk.next, 60);
      expect(chunk.alignedEnd, isFalse);
    });

    test('batas halaman tidak membelah karakter UTF-8', () {
      final all = Uint8List.fromList(utf8.encode('é' * 20));
      final chunk = chunkText(
        Uint8List.sublistView(all, 0, 39),
        0,
        1000,
      );
      expect(chunk.text, 'é' * 19);
      expect(chunk.next, 38);
      expect(chunk.alignedEnd, isFalse);
    });

    test('UTF-8 multibyte tidak rusak di batas halaman', () {
      const text = 'ééé\nñññ\n漢字\n';
      final bytes = Uint8List.fromList(utf8.encode(text));
      final chunk = chunkText(bytes, 0, bytes.length);
      expect(chunk.text, text);
    });
  });

  group('hasLineLongerThan', () {
    test('mendeteksi baris panjang di antara baris biasa', () {
      expect(hasLineLongerThan('pendek\n${'x' * 30}\n', 10), isTrue);
      expect(hasLineLongerThan('pendek\nx\n', 10), isFalse);
      expect(hasLineLongerThan('', 10), isFalse);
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

  group('LargeFileReader', () {
    late Directory temp;

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('ncode_reader_');
    });

    tearDown(() async {
      await temp.delete(recursive: true);
    });

    test('baris sangat panjang dibaca utuh tanpa byte hilang', () async {
      final content = 'a' * 600000;
      final file = File('${temp.path}/min.js');
      await file.writeAsString(content);

      final reader = LargeFileReader(file.path);
      await reader.open();
      var chunk = await reader.readChunk(0);
      final buffer = StringBuffer(chunk.text);
      var pages = 1;
      while (chunk.next < reader.length && pages < 20) {
        chunk = await reader.readChunk(
          chunk.next,
          alignToLine: chunk.alignedEnd,
        );
        buffer.write(chunk.text);
        pages++;
      }
      await reader.close();

      expect(pages, greaterThan(1));
      expect(buffer.toString(), content);
    });

    test('karakter multibyte utuh di batas halaman', () async {
      final content = 'é' * 5000;
      final file = File('${temp.path}/utf8.txt');
      await file.writeAsString(content);

      final reader = LargeFileReader(file.path);
      await reader.open();
      var chunk = await reader.readChunk(0, pageSize: 255);
      final buffer = StringBuffer(chunk.text);
      while (chunk.next < reader.length) {
        chunk = await reader.readChunk(
          chunk.next,
          pageSize: 255,
          alignToLine: chunk.alignedEnd,
        );
        buffer.write(chunk.text);
      }
      await reader.close();

      expect(buffer.toString(), content);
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

    test('offset kemunculan menunjuk tepat ke kata', () async {
      final file = File('${temp.path}/occ.txt');
      await file.writeAsString('awal\nERROR: gagal dua\nakhir\n');
      final result = searchLargeFileSync(file.path, 'gagal dua');
      expect(result.matches.length, 1);
      final match = result.matches.first;
      expect(match.offset, 5);
      expect(
        utf8.decode(
          (await file.readAsBytes()).sublist(
            match.occurrenceOffset,
            match.occurrenceOffset + 9,
          ),
        ),
        'gagal dua',
      );
    });

    test('baris sangat panjang melaporkan offset kemunculan', () async {
      final file = File('${temp.path}/min.js');
      await file.writeAsString('${'x' * 1100000}NEEDLE${'y' * 200000}');
      final result = searchLargeFileSync(file.path, 'NEEDLE');
      expect(result.matches.length, 1);
      // Baris dimulai di awal file, tetapi potongan yang memuat kemunculan
      // dimulai di batas jendela baca 1 MB.
      expect(result.matches.first.offset, 1024 * 1024);
      expect(result.matches.first.occurrenceOffset, 1100000);
      expect(result.matches.first.line, contains('NEEDLE'));
    });

    test('kata kunci kosong tidak menghasilkan apa pun', () async {
      final file = File('${temp.path}/empty.txt');
      await file.writeAsString('isi\n');
      final result = searchLargeFileSync(file.path, '');
      expect(result.matches, isEmpty);
      expect(result.limitReached, isFalse);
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

    test('tidak ada baris yang terlewat di batas 1 MB', () async {
      final file = File('${temp.path}/big.txt');
      final buffer = StringBuffer();
      for (var i = 0; i < 60000; i++) {
        buffer.writeln('MARKER-${i.toString().padLeft(6, '0')}-pad');
      }
      await file.writeAsString(buffer.toString());
      final result = searchLargeFileSync(file.path, 'MARKER', limit: 70000);
      expect(result.matches.length, 60000);
      expect(result.limitReached, isFalse);
    });

    test('batas hasil dihormati', () async {
      final file = File('${temp.path}/b.txt');
      await file.writeAsString(List.filled(20, 'temukan aku').join('\n'));
      final result = searchLargeFileSync(file.path, 'temukan', limit: 5);
      expect(result.matches.length, 5);
      expect(result.limitReached, isTrue);
    });
  });

  group('shouldUseLightEditor', () {
    test('file kecil dengan kode ringan tetap memakai highlight', () {
      expect(
        shouldUseLightEditor(
          size: 8 * 1024,
          text: 'def halo():\n    return 1\n',
          languageId: 'python',
        ),
        isFalse,
      );
    });

    test('file kode beberapa ribu baris otomatis mode ringan', () {
      final text = List.filled(2000, 'print("halo")').join('\n');
      expect(
        shouldUseLightEditor(
          size: text.length,
          text: text,
          languageId: 'python',
        ),
        isTrue,
      );
    });

    test('file kode 100 KB di bawah batas 1 MB tetap mode ringan', () {
      final text = 'x' * (100 * 1024);
      expect(
        shouldUseLightEditor(
          size: text.length,
          text: text,
          languageId: 'javascript',
        ),
        isTrue,
      );
    });

    test('baris sangat panjang memicu mode ringan', () {
      final text = 'a${'x' * 6000}\n';
      expect(
        shouldUseLightEditor(
          size: text.length,
          text: text,
          languageId: 'dart',
        ),
        isTrue,
      );
    });

    test('markdown dan teks biasa lebih toleran', () {
      final markdown = List.filled(2000, '# judul').join('\n');
      expect(
        shouldUseLightEditor(
          size: markdown.length,
          text: markdown,
          languageId: 'markdown',
        ),
        isFalse,
      );
      expect(
        shouldUseLightEditor(
          size: 2 * 1024 * 1024,
          text: 'x' * 1000,
          languageId: 'plaintext',
        ),
        isTrue,
      );
    });

    test('markdown raksasa atau dengan baris ekstrem jadi mode ringan', () {
      expect(
        shouldUseLightEditor(
          size: 512 * 1024,
          text: '# judul',
          languageId: 'markdown',
        ),
        isTrue,
      );
      final longLine = 'x' * 25000;
      expect(
        shouldUseLightEditor(
          size: longLine.length,
          text: longLine,
          languageId: 'markdown',
        ),
        isTrue,
      );
    });
  });

  group('exceedsLineBudget', () {
    test('menghitung baris dan panjang baris', () {
      expect(
        exceedsLineBudget('a\nb\nc', maxLines: 3, maxLineLength: 10),
        isFalse,
      );
      expect(
        exceedsLineBudget('a\nb\nc', maxLines: 2, maxLineLength: 10),
        isTrue,
      );
      expect(
        exceedsLineBudget('abcdef', maxLines: 10, maxLineLength: 5),
        isTrue,
      );
      expect(
        exceedsLineBudget('ab\ncd', maxLines: 10, maxLineLength: 5),
        isFalse,
      );
    });
  });
}
