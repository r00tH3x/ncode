import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/text_diff.dart';

void main() {
  group('computeLineDiff', () {
    test('teks yang sama tidak menghasilkan perubahan', () {
      final diff = computeLineDiff('a\nb\nc', 'a\nb\nc');
      final stats = computeDiffStats(diff);

      expect(stats.added, 0);
      expect(stats.removed, 0);
      expect(diff.every((line) => line.kind == DiffKind.equal), isTrue);
      expect(foldDiff(diff), isEmpty);
    });

    test('mendeteksi baris yang ditambahkan', () {
      final diff = computeLineDiff('a\nb', 'a\nx\nb');
      final stats = computeDiffStats(diff);

      expect(stats.added, 1);
      expect(stats.removed, 0);
      final added = diff.firstWhere((line) => line.kind == DiffKind.added);
      expect(added.text, 'x');
      expect(added.oldLine, isNull);
      expect(added.newLine, 2);
    });

    test('mendeteksi baris yang dihapus', () {
      final diff = computeLineDiff('a\nb\nc', 'a\nc');
      final stats = computeDiffStats(diff);

      expect(stats.added, 0);
      expect(stats.removed, 1);
      final removed = diff.firstWhere((line) => line.kind == DiffKind.removed);
      expect(removed.text, 'b');
      expect(removed.oldLine, 2);
      expect(removed.newLine, isNull);
    });

    test('mendeteksi baris yang diganti', () {
      final diff = computeLineDiff('a\nb\nc', 'a\nB\nc');
      final stats = computeDiffStats(diff);

      expect(stats.added, 1);
      expect(stats.removed, 1);
      expect(
        diff.where((line) => line.kind == DiffKind.removed).single.text,
        'b',
      );
      expect(
        diff.where((line) => line.kind == DiffKind.added).single.text,
        'B',
      );
    });

    test('menangani file kosong dan newline di akhir', () {
      expect(computeDiffStats(computeLineDiff('', 'a\nb')).added, 2);
      expect(computeDiffStats(computeLineDiff('a\nb', '')).removed, 2);
      expect(computeDiffStats(computeLineDiff('a\nb', 'a\nb\n')).added, 1);
    });

    test('menormalkan CRLF', () {
      final diff = computeLineDiff('a\r\nb\r\n', 'a\nb\n');
      expect(computeDiffStats(diff).hasChanges, isFalse);
    });
  });

  group('foldDiff', () {
    test('menyembunyikan baris sama yang jauh dari perubahan', () {
      final oldText = List<String>.generate(40, (index) => 'baris $index');
      final newText = List<String>.of(oldText);
      newText[20] = 'baris berubah';

      final diff = computeLineDiff(
        oldText.join('\n'),
        newText.join('\n'),
      );
      final rows = foldDiff(diff, context: 3);

      expect(rows.any((row) => row.isGap), isTrue);
      expect(rows.length, lessThan(diff.length));
      expect(
        rows.where((row) => !row.isGap).length,
        lessThan(diff.length),
      );
    });

    test('tanpa perubahan menghasilkan daftar kosong', () {
      expect(foldDiff(computeLineDiff('a\nb', 'a\nb')), isEmpty);
    });
  });
}
