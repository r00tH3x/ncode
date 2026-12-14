import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/recent_files.dart';

RecentFile file(String path, int minute) {
  return RecentFile(
    path: path,
    openedAt: DateTime(2026, 12, 14, 10, minute),
  );
}

void main() {
  group('mergeRecentFiles', () {
    test('entri baru masuk ke urutan teratas', () {
      final merged = mergeRecentFiles(
        <RecentFile>[file('/a.txt', 1), file('/b.txt', 2)],
        '/c.txt',
        DateTime(2026, 12, 14, 10, 3),
      );
      expect(merged.map((entry) => entry.path), [
        '/c.txt',
        '/a.txt',
        '/b.txt',
      ]);
    });

    test('path yang sama tidak diduplikasi', () {
      final merged = mergeRecentFiles(
        <RecentFile>[
          file('/a.txt', 1),
          file('/b.txt', 2),
          file('/c.txt', 3),
        ],
        '/b.txt',
        DateTime(2026, 12, 14, 10, 9),
      );
      expect(merged.map((entry) => entry.path), [
        '/b.txt',
        '/a.txt',
        '/c.txt',
      ]);
      expect(merged.first.openedAt.minute, 9);
    });

    test('daftar dipotong sesuai batas', () {
      final current = <RecentFile>[
        for (var i = 0; i < 5; i++) file('/file$i.txt', i),
      ];
      final merged = mergeRecentFiles(
        current,
        '/baru.txt',
        DateTime(2026, 12, 14, 10, 30),
        max: 3,
      );
      expect(merged.length, 3);
      expect(merged.first.path, '/baru.txt');
    });

    test('path kosong diabaikan', () {
      final merged = mergeRecentFiles(
        <RecentFile>[file('/a.txt', 1)],
        '',
        DateTime(2026, 12, 14, 10, 2),
      );
      expect(merged.map((entry) => entry.path), ['/a.txt']);
    });
  });

  group('encode & decode riwayat', () {
    test('bolak-balik tetap sama', () {
      final files = <RecentFile>[file('/a b/c.txt', 1), file('/b.txt', 2)];
      final decoded = decodeRecentFiles(encodeRecentFiles(files));
      expect(decoded.length, 2);
      expect(decoded.first.path, '/a b/c.txt');
      expect(decoded.first.openedAt, files.first.openedAt);
    });

    test('data rusak tidak membuat aplikasi gagal', () {
      expect(decodeRecentFiles(null), isEmpty);
      expect(decodeRecentFiles(''), isEmpty);
      expect(decodeRecentFiles('bukan json'), isEmpty);
      expect(decodeRecentFiles('{"a":1}'), isEmpty);
    });

    test('entri tanpa path/waktu dilewati', () {
      final decoded = decodeRecentFiles(
        '[{"path":"/ok.txt","openedAt":"2026-12-14T10:00:00.000"},'
        '{"path":"","openedAt":"2026-12-14T10:00:00.000"},'
        '{"path":"/tanpa-waktu.txt"},'
        '{"openedAt":"2026-12-14T10:00:00.000"}]',
      );
      expect(decoded.length, 1);
      expect(decoded.single.path, '/ok.txt');
    });
  });

  group('formatRelativeTime', () {
    final now = DateTime(2026, 12, 14, 12, 0);

    test('waktu baru dan menit', () {
      expect(
        formatRelativeTime(DateTime(2026, 12, 14, 11, 59, 30), now: now),
        'baru saja',
      );
      expect(
        formatRelativeTime(DateTime(2026, 12, 14, 11, 55), now: now),
        '5 menit lalu',
      );
    });

    test('jam dan hari', () {
      expect(
        formatRelativeTime(DateTime(2026, 12, 14, 9), now: now),
        '3 jam lalu',
      );
      expect(
        formatRelativeTime(DateTime(2026, 12, 12, 12), now: now),
        '2 hari lalu',
      );
    });

    test('lebih dari sepekan memakai tanggal', () {
      expect(
        formatRelativeTime(DateTime(2026, 11, 2, 8), now: now),
        '02/11/2026',
      );
    });

    test('waktu di masa depan dianggap baru saja', () {
      expect(
        formatRelativeTime(DateTime(2026, 12, 14, 12, 5), now: now),
        'baru saja',
      );
    });

    test('versi bahasa Inggris', () {
      expect(
        formatRelativeTime(
          DateTime(2026, 12, 14, 11, 59, 30),
          now: now,
          languageCode: 'en',
        ),
        'just now',
      );
      expect(
        formatRelativeTime(
          DateTime(2026, 12, 14, 11, 55),
          now: now,
          languageCode: 'en',
        ),
        '5 min ago',
      );
      expect(
        formatRelativeTime(
          DateTime(2026, 12, 14, 9),
          now: now,
          languageCode: 'en',
        ),
        '3 h ago',
      );
      expect(
        formatRelativeTime(
          DateTime(2026, 12, 12, 12),
          now: now,
          languageCode: 'en',
        ),
        '2 d ago',
      );
      expect(
        formatRelativeTime(
          DateTime(2026, 11, 2, 8),
          now: now,
          languageCode: 'en',
        ),
        '11/02/2026',
      );
    });
  });
}
