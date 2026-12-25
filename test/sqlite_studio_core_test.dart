import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/sqlite_studio.dart';
import 'package:sqlite3/open.dart';

/// Di desktop Linux, paket sqlite3 mencari `libsqlite3.so` yang biasanya hanya
/// tersedia kalau paket -dev terpasang. CI punya `libsqlite3.so.0`, jadi
/// arahkan loader ke sana. Di Android/Flutter tidak perlu override.
void configureSqliteForTests() {
  if (!Platform.isLinux) {
    return;
  }
  open.overrideFor(OperatingSystem.linux, () {
    try {
      return DynamicLibrary.open('libsqlite3.so');
    } catch (_) {
      return DynamicLibrary.open('libsqlite3.so.0');
    }
  });
}

void main() {
  configureSqliteForTests();

  group('splitSqlStatements', () {
    test('memisahkan perintah pada titik koma', () {
      final parts =
          splitSqlStatements('CREATE TABLE a(x); INSERT INTO a VALUES (1);');
      expect(parts.length, 2);
      expect(parts.first, 'CREATE TABLE a(x)');
    });

    test('titik koma di dalam string dan komentar tidak memisahkan', () {
      final parts = splitSqlStatements(
        "INSERT INTO a VALUES ('x;y'); -- komentar; tetap\nSELECT 1;",
      );
      expect(parts.length, 2);
      expect(parts.first, contains("'x;y'"));
      expect(parts.last, contains('komentar; tetap'));
      expect(parts.last, contains('SELECT 1'));
    });

    test('komentar saja bukan perintah', () {
      expect(splitSqlStatements('-- hanya komentar\n'), isEmpty);
      expect(splitSqlStatements('   \n\t '), isEmpty);
    });
  });

  group('database SQLite', () {
    late Directory dir;
    late String dbPath;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('ncode_sqlite_');
      dbPath = '${dir.path}/app.db';
      await createSqliteDatabase(dbPath);
    });

    tearDown(() async {
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    });

    test('database baru punya header SQLite yang valid', () async {
      final file = File(dbPath);
      expect(await file.exists(), isTrue);
      expect(await hasSqliteHeader(file), isTrue);
    });

    test('membuat tabel, mengisi data, dan membaca hasil query', () {
      final result = executeSqliteQuery(
        dbPath,
        'CREATE TABLE users (id INTEGER PRIMARY KEY, name TEXT NOT NULL, age INTEGER);'
        "INSERT INTO users (name, age) VALUES ('Ana', 21);"
        "INSERT INTO users (name, age) VALUES ('Budi', 30);"
        'SELECT id, name, age FROM users ORDER BY id;',
      );
      expect(result.columns, <String>['id', 'name', 'age']);
      expect(result.rows.length, 2);
      expect(result.rows.first[1], 'Ana');
      expect(result.hasRows, isTrue);
      expect(result.statementCount, 4);
      expect(result.affectedRows, 2);
    });

    test('batas baris menandai hasil terpotong', () {
      executeSqliteQuery(
        dbPath,
        'CREATE TABLE nums (n INTEGER);'
        'INSERT INTO nums (n) VALUES (1), (2), (3), (4), (5);',
      );
      final result = executeSqliteQuery(
        dbPath,
        'SELECT n FROM nums ORDER BY n;',
        maxRows: 3,
      );
      expect(result.rows.length, 3);
      expect(result.truncated, isTrue);
    });

    test('inspeksi skema dan jumlah baris tabel', () {
      executeSqliteQuery(
        dbPath,
        'CREATE TABLE items (id INTEGER PRIMARY KEY, label TEXT);'
        "INSERT INTO items (label) VALUES ('a'), ('b');"
        'CREATE VIEW item_labels AS SELECT label FROM items;',
      );
      final overview = inspectSqliteDatabase(dbPath);
      expect(overview.name, 'app.db');
      expect(overview.pageSize, greaterThan(0));
      expect(overview.tables.length, 2);
      final items = overview.tables.firstWhere((t) => t.name == 'items');
      expect(items.rowCount, 2);
      expect(items.columnCount, 2);
      expect(items.isView, isFalse);
      final view = overview.tables.firstWhere((t) => t.name == 'item_labels');
      expect(view.isView, isTrue);
      expect(
        overview.objects.any((o) => o.type == 'view'),
        isTrue,
      );
    });

    test('penjelajah tabel memakai rowid dan bisa ubah/hapus', () {
      executeSqliteQuery(
        dbPath,
        'CREATE TABLE people (id INTEGER PRIMARY KEY, name TEXT);'
        "INSERT INTO people (name) VALUES ('Ana'), ('Budi');",
      );
      final page = fetchSqliteTablePage(dbPath, 'people');
      expect(page.columns.map((c) => c.name), <String>['id', 'name']);
      expect(page.rows.length, 2);
      expect(page.editable, isTrue);
      expect(page.rowIdAlias, isNotNull);
      expect(page.rows.first.rowId, isNotNull);

      final updated = updateSqliteRow(
        dbPath,
        'people',
        values: <String, Object?>{'name': 'Ani'},
        rowIdAlias: page.rowIdAlias,
        rowId: page.rows.first.rowId,
      );
      expect(updated, 1);
      var after = fetchSqliteTablePage(dbPath, 'people');
      expect(after.rows.first.values[1], 'Ani');

      final inserted = insertSqliteRow(
        dbPath,
        'people',
        <String, Object?>{'name': 'Citra'},
      );
      expect(inserted, greaterThan(0));
      after = fetchSqliteTablePage(dbPath, 'people');
      expect(after.totalRows, 3);

      final deleted = deleteSqliteRow(
        dbPath,
        'people',
        rowIdAlias: after.rowIdAlias,
        rowId: after.rows.first.rowId,
      );
      expect(deleted, 1);
      after = fetchSqliteTablePage(dbPath, 'people');
      expect(after.totalRows, 2);
    });

    test('tabel tanpa rowid memakai primary key', () {
      executeSqliteQuery(
        dbPath,
        'CREATE TABLE kode (kode TEXT PRIMARY KEY, nama TEXT) WITHOUT ROWID;'
        "INSERT INTO kode VALUES ('A', 'Alpha'), ('B', 'Beta');",
      );
      final page = fetchSqliteTablePage(dbPath, 'kode');
      expect(page.rowIdAlias, isNull);
      expect(page.primaryKeyColumns, <String>['kode']);
      expect(page.editable, isTrue);
      final updated = updateSqliteRow(
        dbPath,
        'kode',
        values: <String, Object?>{'nama': 'Alfa'},
        primaryKey: <String, Object?>{'kode': 'A'},
      );
      expect(updated, 1);
      final after = fetchSqliteTablePage(dbPath, 'kode');
      expect(after.rows.first.values[1], 'Alfa');
    });

    test('view bersifat hanya baca', () {
      executeSqliteQuery(
        dbPath,
        'CREATE TABLE log (id INTEGER PRIMARY KEY, pesan TEXT);'
        "INSERT INTO log (pesan) VALUES ('halo');"
        'CREATE VIEW log_view AS SELECT * FROM log;',
      );
      final page = fetchSqliteTablePage(dbPath, 'log_view');
      expect(page.isView, isTrue);
      expect(page.editable, isFalse);
      expect(page.rows.length, 1);
      expect(
        () => insertSqliteRow(
            dbPath, 'log_view', <String, Object?>{'pesan': 'x'}),
        throwsA(isA<SqliteStudioException>()),
      );
    });

    test('error SQL menjadi SqliteStudioException', () {
      expect(
        () => executeSqliteQuery(dbPath, 'SELECT * FROM tabel_hilang;'),
        throwsA(isA<SqliteStudioException>()),
      );
      expect(
        () => executeSqliteQuery(dbPath, '   '),
        throwsA(isA<SqliteStudioException>()),
      );
    });

    test('CSV memakai header dan escape yang benar', () {
      final result = executeSqliteQuery(
        dbPath,
        "SELECT 'a,b' AS teks, 'kutip\"dalam' AS lain, NULL AS kosong;",
      );
      final csv = sqliteResultToCsv(result);
      final lines = csv.split('\r\n');
      expect(lines.first, 'teks,lain,kosong');
      expect(lines[1], '"a,b","kutip""dalam",');
    });

    test('ekspor JSON dan SQL memakai header dan literal yang benar', () {
      final result = executeSqliteQuery(
        dbPath,
        "SELECT 1 AS id, 'O''Neil' AS nama, NULL AS kosong, "
        "X'0102' AS bin;",
      );
      final json = jsonDecode(sqliteResultToJson(result)) as List<dynamic>;
      expect(json, hasLength(1));
      final row = json.first as Map<String, dynamic>;
      expect(row['id'], 1);
      expect(row['nama'], "O'Neil");
      expect(row['kosong'], isNull);
      expect(row['bin'], base64Encode(<int>[1, 2]));

      final sql = sqliteResultToSqlInserts(result);
      expect(
        sql,
        'INSERT INTO "hasil_query" ("id", "nama", "kosong", "bin") '
        "VALUES (1, 'O''Neil', NULL, X'0102');",
      );
      final custom = sqliteResultToSqlInserts(result, table: 'salinan');
      expect(custom, contains('INSERT INTO "salinan"'));
    });

    test('ekspor hasil query menulis file unik di folder database', () {
      final result = executeSqliteQuery(
        dbPath,
        "SELECT 1 AS id, 'satu' AS nama;",
      );
      final first = writeSqliteQueryExportSync(
        databasePath: dbPath,
        result: result,
        format: 'csv',
      );
      expect(first, endsWith('/app-hasil.csv'));
      expect(File(first).readAsStringSync(), 'id,nama\r\n1,satu');

      final second = writeSqliteQueryExportSync(
        databasePath: dbPath,
        result: result,
        format: 'json',
      );
      expect(second, endsWith('/app-hasil.json'));
      final decoded = jsonDecode(File(second).readAsStringSync());
      expect(decoded, <dynamic>[
        <String, dynamic>{'id': 1, 'nama': 'satu'},
      ]);

      final again = writeSqliteQueryExportSync(
        databasePath: dbPath,
        result: result,
        format: 'csv',
      );
      expect(again, endsWith('/app-hasil(1).csv'));
      expect(File(first).readAsStringSync(), 'id,nama\r\n1,satu');
      expect(
        () => writeSqliteQueryExportSync(
          databasePath: dbPath,
          result: result,
          format: 'xml',
        ),
        throwsA(isA<SqliteStudioException>()),
      );
      expect(
        () => writeSqliteQueryExportSync(
          databasePath: '${dir.path}/tidak-ada.db',
          result: result,
          format: 'csv',
        ),
        throwsA(isA<SqliteStudioException>()),
      );
    });

    test('format nilai menangani NULL, BLOB, dan teks panjang', () {
      expect(formatSqliteValue(null), 'NULL');
      expect(
          formatSqliteValue(Uint8List.fromList(<int>[1, 2, 3])), '<BLOB 3 B>');
      expect(formatSqliteValue('a\nb'), 'a b');
      expect(formatSqliteValue('x' * 10, maxLength: 4), 'xxxx…');
    });
  });

  group('file database', () {
    late Directory dir;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('ncode_sqlite_files_');
    });

    tearDown(() async {
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    });

    test('pemindaian menemukan database valid dan mengabaikan file lain',
        () async {
      final valid = '${dir.path}/data.sqlite';
      await createSqliteDatabase(valid);
      await File('${dir.path}/catatan.txt').writeAsString('bukan database');
      await File('${dir.path}/palsu.db').writeAsString('bukan sqlite');
      await Directory('${dir.path}/sub').create();
      await createSqliteDatabase('${dir.path}/sub/lain.db3');

      final found = scanSqliteDatabasesSync(dir.path);
      expect(found.length, 2);
      expect(
        found.map((f) => f.relativePath),
        <String>['data.sqlite', 'sub/lain.db3'],
      );
    });

    test('impor menolak file yang bukan SQLite', () async {
      final fake = '${dir.path}/fake.db';
      await File(fake).writeAsString('hello world, definitely not sqlite');
      await expectLater(
        importSqliteDatabase(sourcePath: fake, targetDir: '${dir.path}/out'),
        throwsA(isA<SqliteStudioException>()),
      );
    });

    test('impor menyalin dengan nama unik', () async {
      final source = '${dir.path}/source.db';
      await createSqliteDatabase(source);
      final first = await importSqliteDatabase(
        sourcePath: source,
        targetDir: '${dir.path}/proyek',
      );
      final second = await importSqliteDatabase(
        sourcePath: source,
        targetDir: '${dir.path}/proyek',
      );
      expect(first, '${dir.path}/proyek/source.db');
      expect(second, '${dir.path}/proyek/source(1).db');
    });

    test('hapus database ikut membersihkan file WAL', () async {
      final path = '${dir.path}/hapus.db';
      await createSqliteDatabase(path);
      await File('$path-wal').writeAsString('wal');
      await File('$path-shm').writeAsString('shm');
      await deleteSqliteDatabase(path);
      expect(await File(path).exists(), isFalse);
      expect(await File('$path-wal').exists(), isFalse);
      expect(await File('$path-shm').exists(), isFalse);
    });

    test('ekstensi dan nama unik divalidasi', () async {
      expect(hasSqliteExtension('a.DB'), isTrue);
      expect(hasSqliteExtension('a.sqlite3'), isTrue);
      expect(hasSqliteExtension('a.txt'), isFalse);
      final unique = await uniqueSqlitePath(dir.path, 'x.db');
      expect(unique, '${dir.path}/x.db');
    });
  });
}
