import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/workspace_registry.dart';

void main() {
  group('WorkspaceInfo', () {
    test('proyek bawaan memakai folder lama Ncode', () {
      final workspace = defaultWorkspaceInfo();
      expect(workspace.id, kDefaultWorkspaceId);
      expect(workspace.folder, kDefaultWorkspaceFolder);
      expect(workspace.isDefault, isTrue);
    });

    test('encode dan decode mempertahankan semua proyek', () {
      const workspaces = <WorkspaceInfo>[
        WorkspaceInfo(
          id: kDefaultWorkspaceId,
          name: 'Proyek utama',
          folder: 'Ncode',
          isDefault: true,
        ),
        WorkspaceInfo(
          id: 'ws-1',
          name: 'Blog',
          folder: 'Ncode-projects/Blog',
        ),
      ];

      final decoded = decodeWorkspaces(encodeWorkspaces(workspaces));
      expect(decoded.length, 2);
      expect(decoded.first.id, kDefaultWorkspaceId);
      expect(decoded.first.isDefault, isTrue);
      expect(decoded.last.name, 'Blog');
      expect(decoded.last.folder, 'Ncode-projects/Blog');
      expect(decoded.last.isDefault, isFalse);
    });

    test('data rusak diabaikan tanpa melempar error', () {
      expect(decodeWorkspaces(null), isEmpty);
      expect(decodeWorkspaces('bukan json'), isEmpty);
      expect(decodeWorkspaces('{}'), isEmpty);
      expect(decodeWorkspaces('["bukan objek"]'), isEmpty);
      expect(
        decodeWorkspaces(
          '[{"id":"","name":"x","folder":"Ncode"},'
          '{"id":"a","name":"x","folder":""},'
          '{"id":"b","name":"x","folder":"../luar"},'
          '{"id":"c","name":"aman","folder":"Ncode-projects/c"}]',
        ).map((workspace) => workspace.id),
        <String>['c'],
      );
    });

    test('id ganda hanya dipakai sekali', () {
      final decoded = decodeWorkspaces(
        '[{"id":"x","name":"Satu","folder":"Ncode-projects/x"},'
        '{"id":"x","name":"Dua","folder":"Ncode-projects/y"}]',
      );
      expect(decoded.length, 1);
      expect(decoded.single.name, 'Satu');
    });
  });

  group('sanitizeWorkspaceFolder', () {
    test('membuang karakter terlarang dan merapikan spasi', () {
      expect(sanitizeWorkspaceFolder('  Blog / Pribadi  '), 'Blog Pribadi');
      expect(
          sanitizeWorkspaceFolder('a:b*c?d"e<f>g|h\\i'), 'a b c d e f g h i');
    });

    test('nama kosong menjadi proyek', () {
      expect(sanitizeWorkspaceFolder('   '), 'proyek');
      expect(sanitizeWorkspaceFolder('///'), 'proyek');
    });

    test('nama tersembunyi tidak dimulai dengan titik', () {
      expect(sanitizeWorkspaceFolder('.rahasia'), 'proyek.rahasia');
    });

    test('nama panjang dipotong', () {
      final folder = sanitizeWorkspaceFolder('a' * 100);
      expect(folder.length, 48);
    });
  });

  group('uniqueWorkspaceFolder', () {
    test('memakai nama dasar kalau belum dipakai', () {
      expect(uniqueWorkspaceFolder(<String>[], 'Blog'), 'Blog');
    });

    test('menambahkan nomor saat bentrok tanpa peduli kapitalisasi', () {
      expect(
        uniqueWorkspaceFolder(<String>['blog', 'Blog (2)'], 'BLOG'),
        'BLOG (3)',
      );
    });

    test('nama kosong tetap menghasilkan folder unik', () {
      final first = uniqueWorkspaceFolder(<String>[], '   ');
      expect(first, 'proyek');
      expect(uniqueWorkspaceFolder(<String>[first], '   '), 'proyek (2)');
    });
  });
}
