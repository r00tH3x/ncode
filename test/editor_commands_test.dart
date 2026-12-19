import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/editor_commands.dart';

void main() {
  group('duplicateLine', () {
    test('menduplikasi baris tengah', () {
      final edit = duplicateLine('satu\ndua\ntiga', 5);
      expect(edit.text, 'satu\ndua\ndua\ntiga');
      expect(edit.selectionStart, 9);
    });

    test('menduplikasi baris pertama', () {
      final edit = duplicateLine('abc\ndef', 0);
      expect(edit.text, 'abc\nabc\ndef');
      expect(edit.selectionStart, 4);
    });

    test('menduplikasi baris terakhir tanpa newline', () {
      final edit = duplicateLine('abc\ndef', 5);
      expect(edit.text, 'abc\ndef\ndef');
      expect(edit.selectionStart, 9);
    });

    test('kursor berada di kolom yang sama pada salinan', () {
      final edit = duplicateLine('  halo dunia\nx', 7);
      expect(edit.text, '  halo dunia\n  halo dunia\nx');
      expect(edit.selectionStart, 20);
    });

    test('teks kosong menghasilkan satu baris kosong baru', () {
      final edit = duplicateLine('', 0);
      expect(edit.text, '\n');
      expect(edit.selectionStart, 1);
    });

    test('offset di luar teks dipotong ke batas', () {
      final edit = duplicateLine('abc', 99);
      expect(edit.text, 'abc\nabc');
      expect(edit.selectionStart, 7);
    });
  });

  group('commentSyntaxFor', () {
    test('bahasa umum memakai komentar baris', () {
      expect(commentSyntaxFor('javascript')?.prefix, '// ');
      expect(commentSyntaxFor('dart')?.prefix, '// ');
      expect(commentSyntaxFor('python')?.prefix, '# ');
      expect(commentSyntaxFor('sql')?.prefix, '-- ');
      expect(commentSyntaxFor('json')?.prefix, '// ');
    });

    test('html memakai komentar blok', () {
      final syntax = commentSyntaxFor('html');
      expect(syntax?.prefix, '<!-- ');
      expect(syntax?.suffix, ' -->');
      expect(syntax?.isBlock, isTrue);
    });

    test('bahasa tak dikenal tidak didukung', () {
      expect(commentSyntaxFor('plaintext'), isNull);
    });
  });

  group('toggleLineComment', () {
    const slash = CommentSyntax(prefix: '// ');

    test('menambahkan komentar pada baris kursor', () {
      final edit = toggleLineComment('kode', 0, 0, slash);
      expect(edit.text, '// kode');
      expect(edit.selectionStart, 3);
    });

    test('menghapus komentar kalau sudah berkomentar', () {
      final edit = toggleLineComment('// kode', 0, 0, slash);
      expect(edit.text, 'kode');
      expect(edit.selectionStart, 0);
    });

    test('indentasi dipertahankan', () {
      final edit = toggleLineComment('    nilai = 1;', 6, 6, slash);
      expect(edit.text, '    // nilai = 1;');
      expect(edit.selectionStart, 9);
    });

    test('beberapa baris terpilih dikomentari semua', () {
      final edit = toggleLineComment('a\nb\nc', 0, 5, slash);
      expect(edit.text, '// a\n// b\n// c');
      expect(edit.selectionStart, 0);
      expect(edit.selectionEnd, 14);
    });

    test('baris kosong tidak ikut diberi komentar', () {
      final edit = toggleLineComment('a\n\nb', 0, 4, slash);
      expect(edit.text, '// a\n\n// b');
    });

    test('toggle dua kali mengembalikan teks semula', () {
      const text = 'satu\ndua\n  tiga\n';
      final first = toggleLineComment(text, 0, text.length, slash);
      final second = toggleLineComment(
        first.text,
        first.selectionStart,
        first.selectionEnd,
        slash,
      );
      expect(second.text, text);
    });

    test('komentar blok HTML ditambahkan dan dihapus', () {
      const html = CommentSyntax(prefix: '<!-- ', suffix: ' -->');
      final on = toggleLineComment('<p>halo</p>', 0, 0, html);
      expect(on.text, '<!-- <p>halo</p> -->');
      final off = toggleLineComment(on.text, 0, 0, html);
      expect(off.text, '<p>halo</p>');
    });

    test('seleksi kosong pada baris kosong tidak mengubah apa pun', () {
      final edit = toggleLineComment('\n\n', 1, 1, slash);
      expect(edit.text, '\n\n');
    });

    test('komentar pada baris terakhir tanpa newline', () {
      final edit = toggleLineComment('a\nb', 2, 2, slash);
      expect(edit.text, 'a\n// b');
    });
  });

  group('moveCaretVertically', () {
    test('mempertahankan kolom saat pindah baris', () {
      const text = 'abcdef\nghi\njklmno';
      expect(moveCaretVertically(text, 9, -1), 2);
      expect(moveCaretVertically(text, 7, -1), 0);
      expect(moveCaretVertically(text, 2, 1), 9);
    });

    test('berhenti di akhir baris tujuan yang lebih pendek', () {
      const text = 'abcdef\ngh\nijkl';
      expect(moveCaretVertically(text, 5, 1), 9);
      expect(moveCaretVertically(text, 12, -1), 9);
    });

    test('tidak berpindah di luar batas dokumen', () {
      expect(moveCaretVertically('a\nb', 0, -1), 0);
      expect(moveCaretVertically('a\nb', 3, 1), 3);
      expect(moveCaretVertically('a\nb', 99, 0), 3);
    });

    test('teks kosong tetap di offset nol', () {
      expect(moveCaretVertically('', 0, 1), 0);
    });
  });

  group('insertLineAt', () {
    test('menyisipkan baris di bawah dengan indentasi yang sama', () {
      const text = 'a\n    b\nc';
      final edit = insertLineAt(text, 6, above: false);
      expect(edit.text, 'a\n    b\n    \nc');
      expect(edit.selectionStart, 12);
      expect(edit.selectionEnd, 12);
    });

    test('menyisipkan baris di atas dengan indentasi yang sama', () {
      const text = 'a\n  b\nc';
      final edit = insertLineAt(text, 4, above: true);
      expect(edit.text, 'a\n  \n  b\nc');
      expect(edit.selectionStart, 4);
    });

    test('menyisipkan baris di bawah baris terakhir tanpa newline', () {
      final edit = insertLineAt('  akhir', 7, above: false);
      expect(edit.text, '  akhir\n  ');
      expect(edit.selectionStart, 10);
    });

    test('menyisipkan baris di atas baris pertama', () {
      final edit = insertLineAt('kode', 2, above: true);
      expect(edit.text, '\nkode');
      expect(edit.selectionStart, 0);
    });

    test('teks kosong menghasilkan baris baru', () {
      final below = insertLineAt('', 0, above: false);
      expect(below.text, '\n');
      expect(below.selectionStart, 1);
    });
  });

  group('deleteLines', () {
    test('menghapus baris tengah beserta newline-nya', () {
      final edit = deleteLines('satu\ndua\ntiga', 6, 6);
      expect(edit.text, 'satu\ntiga');
      expect(edit.selectionStart, 5);
    });

    test('menghapus baris terakhir ikut menghapus newline sebelumnya', () {
      final edit = deleteLines('satu\ndua', 6, 6);
      expect(edit.text, 'satu');
      expect(edit.selectionStart, 4);
    });

    test('menghapus rentang beberapa baris', () {
      final edit = deleteLines('a\nb\nc\nd', 2, 5);
      expect(edit.text, 'a\nd');
      expect(edit.selectionStart, 2);
    });

    test('seleksi yang berakhir di awal baris berikut tidak menghapusnya', () {
      final edit = deleteLines('a\nb\nc\nd', 0, 4);
      expect(edit.text, 'c\nd');
      expect(edit.selectionStart, 0);
    });

    test('menghapus baris kosong terakhir di teks bernewline', () {
      final edit = deleteLines('a\nb\n', 4, 4);
      expect(edit.text, 'a\nb');
      expect(edit.selectionStart, 3);
    });

    test('semua teks terhapus menyisakan teks kosong', () {
      final edit = deleteLines('a', 0, 0);
      expect(edit.text, '');
      expect(edit.selectionStart, 0);
      expect(deleteLines('', 0, 0).text, '');
    });
  });

  group('moveLines', () {
    test('memindah baris ke bawah dan mempertahankan kolom kursor', () {
      const text = 'satu\ndua\ntiga';
      final edit = moveLines(text, 6, 6, 1);
      expect(edit.text, 'satu\ntiga\ndua');
      expect(edit.selectionStart, 11);
    });

    test('memindah baris ke atas', () {
      const text = 'satu\ndua\ntiga';
      final edit = moveLines(text, 10, 10, -1);
      expect(edit.text, 'satu\ntiga\ndua');
      expect(edit.selectionStart, 6);
    });

    test('memindah blok beberapa baris dan menjaga seleksinya', () {
      const text = 'a\nb\nc\nd';
      final edit = moveLines(text, 2, 5, 1);
      expect(edit.text, 'a\nd\nb\nc');
      expect(
          edit.text.substring(edit.selectionStart, edit.selectionEnd), 'b\nc');
    });

    test('di batas atas atau bawah tidak berubah', () {
      const text = 'a\nb';
      final top = moveLines(text, 0, 0, -1);
      expect(top.text, text);
      expect(top.selectionStart, 0);
      final bottom = moveLines(text, 2, 2, 1);
      expect(bottom.text, text);
      expect(bottom.selectionStart, 2);
    });

    test('seleksi terbalik tetap dipindah dengan benar', () {
      const text = 'a\nb\nc';
      final edit = moveLines(text, 4, 2, 1);
      expect(edit.text, 'a\nc\nb');
      expect(edit.selectionStart, 4);
      expect(edit.selectionEnd, 5);
    });

    test('baris terakhir tanpa newline dan newline di akhir tetap aman', () {
      expect(moveLines('a\nb', 0, 0, 1).text, 'b\na');
      expect(moveLines('a\nb\n', 2, 2, -1).text, 'b\na\n');
    });
  });
}
