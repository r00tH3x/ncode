import 'dart:convert';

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

    test('template Node memakai modul bawaan tanpa dependensi npm', () {
      final template = templateById('node');
      expect(template, isNotNull);
      final files = <String, String>{
        for (final file in template!.files) file.path: file.content,
      };
      expect(files['server.js'], contains('node:http'));
      expect(files['server.js'], isNot(contains('express')));
      expect(files['package.json'], isNot(contains('dependencies')));
      expect(files['server.js'], contains('process.env.PORT'));
      expect(files['server.js'], contains('process.env.HOST'));
    });

    test('template CRUD menyiapkan server Node dan database SQLite', () {
      final template = templateById('crud');
      expect(template, isNotNull);
      final files = <String, String>{
        for (final file in template!.files) file.path: file.content,
      };

      expect(template.devServer?.nodeEntry, 'server.js');
      expect(template.devServer?.port, 8080);
      expect(files['server.js'], contains('node:http'));
      expect(files['server.js'], isNot(contains('node:sqlite')));
      expect(files['server.js'], isNot(contains('express')));
      expect(files['public/index.html'], contains('Catatan Ncode'));
      expect(files['public/app.js'], contains('/api/catatan'));
      expect(files['data/catatan.json'], contains('Coba template CRUD Ncode'));
      expect(files['database/schema.sql'], contains('CREATE TABLE'));

      final database = template.files.singleWhere(
        (file) => file.path == 'database/catatan.db',
      );
      expect(database.bytesBase64, isNotNull);
      final bytes = base64Decode(database.bytesBase64!);
      expect(String.fromCharCodes(bytes.take(15)), 'SQLite format 3');
    });
  });
}
