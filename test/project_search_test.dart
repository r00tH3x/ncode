import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/services/project_search_service.dart';
import 'package:ncode/services/template_service.dart';

void main() {
  group('ProjectSearchService.matchText', () {
    const service = ProjectSearchService();

    test('mencatat baris, kolom, offset, dan preview', () {
      const text = 'baris satu\nHalo dunia\nbaris tiga';
      final matches = service.matchText(
        path: '/tmp/a.txt',
        relativePath: 'a.txt',
        text: text,
        pattern: RegExp('dunia'),
      );

      expect(matches, hasLength(1));
      final match = matches.single;
      expect(match.line, 2);
      expect(match.column, 6);
      expect(match.offset, text.indexOf('dunia'));
      expect(match.length, 5);
      expect(match.preview, 'Halo dunia');
    });

    test('menghormati batas hasil', () {
      final matches = service.matchText(
        path: '/tmp/a.txt',
        relativePath: 'a.txt',
        text: List.filled(10, 'x').join('\n'),
        pattern: RegExp('x'),
        maxResults: 4,
      );
      expect(matches, hasLength(4));
    });

    test('melewati hasil kosong', () {
      final matches = service.matchText(
        path: '/tmp/a.txt',
        relativePath: 'a.txt',
        text: 'abc',
        pattern: RegExp('x*'),
      );
      expect(matches, isEmpty);
    });

    test('mendukung regex dengan grup', () {
      final matches = service.matchText(
        path: '/tmp/a.txt',
        relativePath: 'a.txt',
        text: 'email: budi@nusacode.id',
        pattern: RegExp(r'(\w+)@(\w+)'),
      );
      expect(matches, hasLength(1));
      expect(matches.single.preview, contains('budi@nusacode'));
    });
  });

  group('Template proyek', () {
    test('setiap template punya id unik dan file', () {
      final ids = kProjectTemplates.map((template) => template.id).toList();
      expect(ids.toSet().length, ids.length);
      for (final template in kProjectTemplates) {
        expect(template.files, isNotEmpty);
        expect(template.folderName, isNotEmpty);
      }
    });

    test('templateById menemukan template yang ada', () {
      expect(templateById('html')?.name, isNotNull);
      expect(templateById('tidak-ada'), isNull);
    });
  });
}
