import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/http_range.dart';

void main() {
  group('parseHttpRange', () {
    test('tanpa header atau kosong berarti kirim file utuh', () {
      expect(parseHttpRange(null, 100).kind, HttpRangeKind.none);
      expect(parseHttpRange('', 100).kind, HttpRangeKind.none);
      expect(parseHttpRange('   ', 100).kind, HttpRangeKind.none);
    });

    test('rentang awal-akhir, terbuka, dan akhiran', () {
      final closed = parseHttpRange('bytes=0-9', 100);
      expect(closed.kind, HttpRangeKind.partial);
      expect(closed.start, 0);
      expect(closed.end, 9);
      expect(closed.length, 10);

      final openEnd = parseHttpRange('bytes=90-', 100);
      expect(openEnd.kind, HttpRangeKind.partial);
      expect(openEnd.start, 90);
      expect(openEnd.end, 99);

      final suffix = parseHttpRange('bytes=-10', 100);
      expect(suffix.kind, HttpRangeKind.partial);
      expect(suffix.start, 90);
      expect(suffix.end, 99);

      final bigSuffix = parseHttpRange('bytes=-500', 100);
      expect(bigSuffix.kind, HttpRangeKind.partial);
      expect(bigSuffix.start, 0);
      expect(bigSuffix.end, 99);
    });

    test('ujung rentang di luar ukuran file di-clamp', () {
      final result = parseHttpRange('bytes=95-500', 100);
      expect(result.kind, HttpRangeKind.partial);
      expect(result.start, 95);
      expect(result.end, 99);
      expect(result.length, 5);
    });

    test('format tidak dikenal diabaikan', () {
      for (final header in <String>[
        'items=0-1',
        'bytes=abc',
        'bytes=abc-def',
        'bytes=-',
        'bytes=0-1,3-4',
        'bytes=5',
      ]) {
        expect(
          parseHttpRange(header, 100).kind,
          HttpRangeKind.ignored,
          reason: header,
        );
      }
    });

    test('rentang tidak terpenuhi menghasilkan unsatisfiable', () {
      for (final header in <String>[
        'bytes=100-',
        'bytes=200-300',
        'bytes=50-40',
        'bytes=-0',
      ]) {
        expect(
          parseHttpRange(header, 100).kind,
          HttpRangeKind.unsatisfiable,
          reason: header,
        );
      }
      expect(
        parseHttpRange('bytes=0-0', 0).kind,
        HttpRangeKind.unsatisfiable,
      );
    });

    test('spasi dan huruf besar pada unit bytes diterima', () {
      final result = parseHttpRange(' BYTES=2-4 ', 10);
      expect(result.kind, HttpRangeKind.partial);
      expect(result.start, 2);
      expect(result.end, 4);
    });
  });
}
