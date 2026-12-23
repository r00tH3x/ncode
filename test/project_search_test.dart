import 'dart:convert';
import 'dart:io' show gzip;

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

    test('template CRUD memakai SQLite WASM untuk baca/tulis database', () {
      final template = templateById('crud');
      expect(template, isNotNull);
      final files = <String, TemplateFile>{
        for (final file in template!.files) file.path: file,
      };
      final texts = <String, String>{
        for (final file in template.files) file.path: file.content,
      };

      expect(template.devServer?.nodeEntry, 'server.js');
      expect(template.devServer?.port, 8080);
      expect(texts['server.js'], contains('node:http'));
      expect(texts['server.js'], contains('sql-wasm.cjs'));
      expect(texts['server.js'], contains('new SQL.Database'));
      expect(texts['server.js'], isNot(contains('node:sqlite')));
      expect(texts['server.js'], isNot(contains('express')));
      expect(texts['public/index.html'], contains('SQLite WASM'));
      expect(texts['public/app.js'], contains('/api/catatan'));
      expect(texts['database/schema.sql'], contains('diubah_pada'));
      expect(files.containsKey('data/catatan.json'), isFalse);

      final database = files['database/catatan.db']!;
      expect(database.bytesBase64, isNotNull);
      final bytes = base64Decode(database.bytesBase64!);
      expect(String.fromCharCodes(bytes.take(15)), 'SQLite format 3');

      final js = files['vendor/sql-wasm.cjs']!;
      expect(js.gzipBase64, isNotNull);
      expect(js.bytesBase64, isNull);
      final wasm = files['vendor/sql-wasm.wasm']!;
      expect(wasm.gzipBase64, isNotNull);
      final wasmBytes = gzip.decode(base64Decode(wasm.gzipBase64!));
      expect(
        wasmBytes.sublist(0, 4),
        <int>[0x00, 0x61, 0x73, 0x6d],
      );
      expect(files.containsKey('vendor/sql.js-LICENSE.txt'), isTrue);
    });
  });
}
