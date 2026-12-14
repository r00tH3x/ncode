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
}
