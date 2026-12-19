import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/editor_nav.dart';

void main() {
  group('lineCount', () {
    test('teks kosong tetap satu baris', () {
      expect(lineCount(''), 1);
    });

    test('menghitung newline termasuk baris kosong di akhir', () {
      expect(lineCount('a'), 1);
      expect(lineCount('a\n'), 2);
      expect(lineCount('a\nb\nc'), 3);
      expect(lineCount('\n\n'), 3);
    });
  });

  group('offsetForLine', () {
    test('baris pertama di offset nol', () {
      expect(offsetForLine('abc\ndef', 1), 0);
      expect(offsetForLine('', 1), 0);
    });

    test('baris berikutnya dihitung setelah newline', () {
      expect(offsetForLine('abc\ndef', 2), 4);
      expect(offsetForLine('abc\ndef\nghi', 3), 8);
    });

    test('baris di luar jangkauan mengembalikan -1', () {
      expect(offsetForLine('abc\ndef', 3), -1);
      expect(offsetForLine('', 2), -1);
    });

    test('CRLF tidak menggeser perhitungan baris', () {
      expect(offsetForLine('a\r\nb', 2), 3);
    });
  });

  group('lineOfOffset', () {
    test('offset di awal dan tengah baris', () {
      expect(lineOfOffset('abc\ndef', 0), 1);
      expect(lineOfOffset('abc\ndef', 3), 1);
      expect(lineOfOffset('abc\ndef', 4), 2);
      expect(lineOfOffset('abc\ndef', 7), 2);
    });

    test('offset di luar teks dipotong ke batas', () {
      expect(lineOfOffset('abc\ndef', 999), 2);
      expect(lineOfOffset('abc\ndef', -5), 1);
    });
  });

  group('columnOfOffset', () {
    test('kolom dihitung dari awal baris', () {
      expect(columnOfOffset('abc\ndef', 0), 1);
      expect(columnOfOffset('abc\ndef', 2), 3);
      expect(columnOfOffset('abc\ndef', 4), 1);
      expect(columnOfOffset('abc\ndef', 6), 3);
    });

    test('kolom pada newline adalah akhir baris', () {
      expect(columnOfOffset('abc\ndef', 3), 4);
    });
  });

  test('bolak-balik baris dan offset konsisten', () {
    const text = 'satu\ndua\ntiga\n\nlima';
    for (var line = 1; line <= lineCount(text); line++) {
      final offset = offsetForLine(text, line);
      expect(offset, isNot(-1));
      expect(lineOfOffset(text, offset), line);
    }
  });

  group('editorStatusFor', () {
    test('menghitung baris, kolom, total baris, dan seleksi', () {
      const text = 'satu\ndua\ntiga';
      final status = editorStatusFor(text, 6);
      expect(status.line, 2);
      expect(status.column, 2);
      expect(status.totalLines, 3);
      expect(status.selectedCharacters, 0);
    });

    test('jumlah karakter terpilih dihitung dari kedua arah', () {
      final forward =
          editorStatusFor('abcdef', 4, selectionStart: 1, selectionEnd: 4);
      expect(forward.selectedCharacters, 3);
      final backward =
          editorStatusFor('abcdef', 1, selectionStart: 4, selectionEnd: 1);
      expect(backward.selectedCharacters, 3);
    });

    test('offset di luar teks dipotong dan pilihan tidak valid diabaikan', () {
      final status = editorStatusFor('abc', 99);
      expect(status.line, 1);
      expect(status.column, 4);
      expect(status.selectedCharacters, 0);
      expect(editorStatusFor('abc', -5).column, 1);
    });

    test('teks kosong tetap satu baris', () {
      final status = editorStatusFor('', 0);
      expect(status.line, 1);
      expect(status.column, 1);
      expect(status.totalLines, 1);
    });
  });
}
