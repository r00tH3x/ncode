import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/console_log.dart';

ConsoleEntry entry(ConsoleSeverity severity, String message) {
  return ConsoleEntry(
    severity: severity,
    message: message,
    time: DateTime(2026, 1, 1),
  );
}

void main() {
  group('matchesConsoleFilter', () {
    test('filter semua menerima semua level', () {
      for (final severity in ConsoleSeverity.values) {
        expect(matchesConsoleFilter(severity, ConsoleFilter.all), isTrue);
      }
    });

    test('filter peringatan menerima peringatan dan error', () {
      expect(
        matchesConsoleFilter(ConsoleSeverity.log, ConsoleFilter.warning),
        isFalse,
      );
      expect(
        matchesConsoleFilter(ConsoleSeverity.warning, ConsoleFilter.warning),
        isTrue,
      );
      expect(
        matchesConsoleFilter(ConsoleSeverity.error, ConsoleFilter.warning),
        isTrue,
      );
    });

    test('filter error hanya menerima error', () {
      expect(
        matchesConsoleFilter(ConsoleSeverity.log, ConsoleFilter.error),
        isFalse,
      );
      expect(
        matchesConsoleFilter(ConsoleSeverity.warning, ConsoleFilter.error),
        isFalse,
      );
      expect(
        matchesConsoleFilter(ConsoleSeverity.error, ConsoleFilter.error),
        isTrue,
      );
    });
  });

  group('filterConsoleEntries', () {
    test('mengembalikan daftar yang sama untuk filter semua', () {
      final entries = [
        entry(ConsoleSeverity.log, 'a'),
        entry(ConsoleSeverity.error, 'b'),
      ];
      expect(filterConsoleEntries(entries, ConsoleFilter.all), same(entries));
    });

    test('menyaring sesuai level', () {
      final entries = [
        entry(ConsoleSeverity.log, 'log'),
        entry(ConsoleSeverity.warning, 'warn'),
        entry(ConsoleSeverity.error, 'error'),
      ];

      final warnings = filterConsoleEntries(entries, ConsoleFilter.warning);
      expect(warnings.map((item) => item.message), ['warn', 'error']);

      final errors = filterConsoleEntries(entries, ConsoleFilter.error);
      expect(errors.map((item) => item.message), ['error']);
    });
  });

  group('appendConsoleEntry', () {
    test('menambahkan pesan baru di akhir', () {
      final entries = <ConsoleEntry>[];
      appendConsoleEntry(entries, entry(ConsoleSeverity.log, 'pertama'));
      appendConsoleEntry(entries, entry(ConsoleSeverity.error, 'kedua'));

      expect(entries.map((item) => item.message), ['pertama', 'kedua']);
    });

    test('membuang pesan lama saat melewati batas', () {
      final entries = <ConsoleEntry>[];
      for (var index = 0; index < 5; index++) {
        appendConsoleEntry(
          entries,
          entry(ConsoleSeverity.log, 'pesan $index'),
          max: 3,
        );
      }

      expect(entries.map((item) => item.message), [
        'pesan 2',
        'pesan 3',
        'pesan 4',
      ]);
    });

    test('batas nol mengosongkan daftar', () {
      final entries = [entry(ConsoleSeverity.log, 'lama')];
      appendConsoleEntry(entries, entry(ConsoleSeverity.log, 'baru'), max: 0);
      expect(entries, isEmpty);
    });
  });

  group('countConsoleSeverity', () {
    test('menghitung jumlah per level', () {
      final entries = [
        entry(ConsoleSeverity.log, 'a'),
        entry(ConsoleSeverity.log, 'b'),
        entry(ConsoleSeverity.error, 'c'),
      ];

      expect(countConsoleSeverity(entries, ConsoleSeverity.log), 2);
      expect(countConsoleSeverity(entries, ConsoleSeverity.warning), 0);
      expect(countConsoleSeverity(entries, ConsoleSeverity.error), 1);
    });
  });
}
