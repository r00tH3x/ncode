import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:sqlite3/sqlite3.dart';

/// Ekstensi file yang dianggap kandidat database SQLite di dalam proyek.
const List<String> kSqliteFileExtensions = <String>[
  '.db',
  '.sqlite',
  '.sqlite3',
  '.db3',
];

/// Jumlah baris bawaan untuk penjelajah tabel.
const int kSqliteDefaultTablePageSize = 100;

/// Batas baris bawaan untuk hasil Query SQL.
const int kSqliteDefaultQueryLimit = 300;

const List<int> _sqliteHeader = <int>[
  0x53, // S
  0x51, // Q
  0x4C, // L
  0x69, // i
  0x74, // t
  0x65, // e
  0x20, // space
  0x66, // f
  0x6F, // o
  0x72, // r
  0x6D, // m
  0x61, // a
  0x74, // t
  0x20, // space
  0x33, // 3
  0x00, // NUL
];

/// Kesalahan yang pesannya bisa diterjemahkan lewat katalog i18n.
class SqliteStudioException implements Exception {
  const SqliteStudioException(
    this.message, [
    this.args = const <String, Object?>{},
  ]);

  final String message;
  final Map<String, Object?> args;

  @override
  String toString() => message;
}

/// Database SQLite yang ditemukan di dalam folder proyek.
class SqliteDatabaseFile {
  const SqliteDatabaseFile({
    required this.path,
    required this.name,
    required this.relativePath,
    required this.sizeBytes,
  });

  final String path;
  final String name;
  final String relativePath;
  final int sizeBytes;
}

/// Satu kolom tabel/views.
class SqliteColumn {
  const SqliteColumn({
    required this.name,
    required this.type,
    required this.notNull,
    required this.primaryKey,
    this.primaryKeyOrder = 0,
    this.defaultValue,
    this.hidden = 0,
  });

  final String name;
  final String type;
  final bool notNull;
  final bool primaryKey;
  final int primaryKeyOrder;
  final String? defaultValue;

  /// Nilai `hidden` dari `PRAGMA table_xinfo`: 0 kolom biasa, 2/3 kolom
  /// generated, 1 kolom tersembunyi tabel virtual.
  final int hidden;

  bool get editable => hidden == 0;
}

/// Ringkasan tabel atau view untuk daftar di tab Tabel.
class SqliteTableSummary {
  const SqliteTableSummary({
    required this.name,
    required this.isView,
    required this.rowCount,
    required this.columnCount,
  });

  final String name;
  final bool isView;
  final int? rowCount;
  final int columnCount;
}

/// Objek skema (`table`, `view`, `index`, `trigger`) dari `sqlite_master`.
class SqliteSchemaObject {
  const SqliteSchemaObject({
    required this.type,
    required this.name,
    required this.tableName,
    required this.sql,
  });

  final String type;
  final String name;
  final String tableName;
  final String? sql;
}

/// Hasil inspeksi satu database.
class SqliteDatabaseOverview {
  const SqliteDatabaseOverview({
    required this.path,
    required this.name,
    required this.sizeBytes,
    required this.sqliteVersion,
    required this.pageSize,
    required this.pageCount,
    required this.encoding,
    required this.tables,
    required this.objects,
  });

  final String path;
  final String name;
  final int sizeBytes;
  final String sqliteVersion;
  final int pageSize;
  final int pageCount;
  final String encoding;
  final List<SqliteTableSummary> tables;
  final List<SqliteSchemaObject> objects;
}

/// Hasil menjalankan satu atau beberapa perintah SQL.
class SqliteQueryResult {
  const SqliteQueryResult({
    required this.columns,
    required this.rows,
    required this.truncated,
    required this.affectedRows,
    required this.statementCount,
    required this.maxRows,
    required this.elapsedMs,
    this.lastInsertRowId,
  });

  final List<String> columns;
  final List<List<Object?>> rows;

  /// True kalau masih ada baris yang tidak diambil karena batas [maxRows].
  final bool truncated;

  /// Total baris yang diubah perintah INSERT/UPDATE/DELETE (tanpa RETURNING).
  final int affectedRows;
  final int statementCount;
  final int maxRows;
  final int elapsedMs;
  final int? lastInsertRowId;

  bool get hasRows => columns.isNotEmpty;
}

/// Satu baris pada penjelajah tabel.
class SqliteTableRow {
  const SqliteTableRow({required this.values, this.rowId});

  /// Nilai kolom sesuai urutan [SqliteTablePage.columns].
  final List<Object?> values;

  /// Rowid SQLite kalau tabel punya rowid (bukan `WITHOUT ROWID`).
  final int? rowId;
}

/// Halaman data satu tabel/views.
class SqliteTablePage {
  const SqliteTablePage({
    required this.table,
    required this.isView,
    required this.editable,
    required this.columns,
    required this.rows,
    required this.totalRows,
    required this.offset,
    required this.limit,
    required this.rowIdAlias,
    required this.primaryKeyColumns,
  });

  final String table;
  final bool isView;

  /// True kalau baris bisa ditambah/diubah/dihapus dari UI.
  final bool editable;
  final List<SqliteColumn> columns;
  final List<SqliteTableRow> rows;
  final int totalRows;
  final int offset;
  final int limit;

  /// Alias rowid yang aman dipakai (`rowid`, `_rowid_`, atau `oid`) untuk
  /// tabel biasa; `null` untuk view atau tabel `WITHOUT ROWID`.
  final String? rowIdAlias;
  final List<String> primaryKeyColumns;
}

/// Nama folder yang tidak dipindai saat mencari database.
const Set<String> _skippedDatabaseFolders = <String>{
  '.git',
  '.dart_tool',
  '.idea',
  '.vscode',
  '.gradle',
  'node_modules',
  'build',
  '.pub-cache',
};

String _baseName(String path) {
  final parts = path.split(RegExp(r'[/\\]'));
  return parts.isEmpty ? path : parts.last;
}

String _quoteIdent(String name) => '"${name.replaceAll('"', '""')}"';

String _formatSqliteError(SqliteException error) {
  final message = error.message.trim();
  if (message.isEmpty) {
    return error.toString();
  }
  return message;
}

T _guard<T>(T Function() body) {
  try {
    return body();
  } on SqliteStudioException {
    rethrow;
  } on SqliteException catch (error) {
    throw SqliteStudioException(
      'Error SQLite: {error}',
      <String, Object?>{'error': _formatSqliteError(error)},
    );
  }
}

Future<bool> hasSqliteHeader(File file) async {
  try {
    final raf = await file.open();
    try {
      final header = await raf.read(16);
      if (header.length < 16) {
        return false;
      }
      for (var i = 0; i < 16; i++) {
        if (header[i] != _sqliteHeader[i]) {
          return false;
        }
      }
      return true;
    } finally {
      await raf.close();
    }
  } catch (_) {
    return false;
  }
}

bool hasSqliteExtension(String path) {
  final lower = path.toLowerCase();
  for (final extension in kSqliteFileExtensions) {
    if (lower.endsWith(extension)) {
      return true;
    }
  }
  return false;
}

/// Mencari database SQLite di dalam [rootPath].
Future<List<SqliteDatabaseFile>> scanSqliteDatabases(String rootPath) async {
  final root = Directory(rootPath);
  if (!await root.exists()) {
    return const <SqliteDatabaseFile>[];
  }
  final found = <SqliteDatabaseFile>[];

  Future<void> walk(Directory directory, String relative) async {
    List<FileSystemEntity> children;
    try {
      children = await directory.list(followLinks: false).toList();
    } catch (_) {
      return;
    }
    for (final entity in children) {
      final name = _baseName(entity.path);
      if (name.startsWith('.impor-') || name.startsWith('.ncode-')) {
        continue;
      }
      final childRelative = relative.isEmpty ? name : '$relative/$name';
      if (entity is Directory) {
        if (_skippedDatabaseFolders.contains(name) || name.startsWith('.')) {
          continue;
        }
        await walk(entity, childRelative);
      } else if (entity is File && hasSqliteExtension(name)) {
        if (!await hasSqliteHeader(entity)) {
          continue;
        }
        int size;
        try {
          size = await entity.length();
        } catch (_) {
          size = 0;
        }
        found.add(
          SqliteDatabaseFile(
            path: entity.path,
            name: name,
            relativePath: childRelative,
            sizeBytes: size,
          ),
        );
      }
    }
  }

  await walk(root, '');
  found.sort(
    (a, b) => a.relativePath.toLowerCase().compareTo(
          b.relativePath.toLowerCase(),
        ),
  );
  return found;
}

/// Membuat file database SQLite baru di [path].
Future<void> createSqliteDatabase(String path) async {
  final file = File(path);
  if (await file.exists()) {
    throw const SqliteStudioException('Database dengan nama itu sudah ada.');
  }
  await file.parent.create(recursive: true);
  _guard(() {
    final db = sqlite3.open(path);
    try {
      // VACUUM memastikan file langsung punya header SQLite yang valid.
      db.execute('VACUUM');
    } finally {
      db.dispose();
    }
  });
}

/// Menyalin file database dari luar proyek ke [targetDir] dengan nama unik.
Future<String> importSqliteDatabase({
  required String sourcePath,
  required String targetDir,
}) async {
  final source = File(sourcePath);
  if (!await source.exists()) {
    throw const SqliteStudioException('File database tidak ditemukan.');
  }
  if (!await hasSqliteHeader(source)) {
    throw const SqliteStudioException(
      'File yang dipilih bukan database SQLite yang valid.',
    );
  }
  final directory = Directory(targetDir);
  await directory.create(recursive: true);
  var name = _baseName(source.path);
  if (name.trim().isEmpty || !hasSqliteExtension(name)) {
    name = 'database.db';
  }
  final targetPath = await uniqueSqlitePath(directory.path, name);
  await source.copy(targetPath);
  return targetPath;
}

/// Path unik untuk file database baru bernama [name] di [dirPath].
Future<String> uniqueSqlitePath(String dirPath, String name) async {
  final sanitized = name.replaceAll(RegExp(r'[/\\]'), '').trim();
  final base = sanitized.isEmpty ? 'database.db' : sanitized;
  var candidate = base;
  var counter = 1;
  while (await File('$dirPath/$candidate').exists()) {
    final dot = base.lastIndexOf('.');
    if (dot > 0) {
      candidate = '${base.substring(0, dot)}($counter)${base.substring(dot)}';
    } else {
      candidate = '$base($counter)';
    }
    counter++;
  }
  return '$dirPath/$candidate';
}

/// Menghapus database beserta file pendamping WAL/journal.
Future<void> deleteSqliteDatabase(String path) async {
  final file = File(path);
  if (!await file.exists()) {
    throw const SqliteStudioException('Database tidak ditemukan.');
  }
  await file.delete();
  for (final suffix in const <String>['-wal', '-shm', '-journal']) {
    final side = File('$path$suffix');
    if (await side.exists()) {
      try {
        await side.delete();
      } catch (_) {
        // File pendamping bisa saja sudah hilang atau terkunci.
      }
    }
  }
}

String? _columnDefault(Object? value) {
  if (value == null) {
    return null;
  }
  return '$value';
}

List<SqliteColumn> _readTableColumns(Database db, String table) {
  final quoted = _quoteIdent(table);
  ResultSet rows;
  try {
    rows = db.select('PRAGMA table_xinfo($quoted)');
  } catch (_) {
    rows = db.select('PRAGMA table_info($quoted)');
  }
  final columns = <SqliteColumn>[];
  for (final row in rows) {
    final pk = (row['pk'] as int?) ?? 0;
    columns.add(
      SqliteColumn(
        name: '${row['name']}',
        type: '${row['type'] ?? ''}',
        notNull: ((row['notnull'] as int?) ?? 0) != 0,
        primaryKey: pk > 0,
        primaryKeyOrder: pk,
        defaultValue: _columnDefault(row['dflt_value']),
        hidden: (row['hidden'] as int?) ?? 0,
      ),
    );
  }
  return columns;
}

String? _rowIdAliasFor(String table, List<SqliteColumn> columns, String? sql) {
  final normalized = sql?.toUpperCase().replaceAll(RegExp(r'\s+'), ' ') ?? '';
  // `) WITHOUT ROWID` (opsional diikuti STRICT atau komentar) tidak punya id.
  if (RegExp(r'\bWITHOUT\s+ROWID\b').hasMatch(normalized)) {
    return null;
  }
  final names = columns.map((column) => column.name.toLowerCase()).toSet();
  for (final candidate in const <String>['rowid', '_rowid_', 'oid']) {
    if (!names.contains(candidate)) {
      return candidate;
    }
  }
  // Ketiga nama rowid tertutup kolom nyata: rowid tetap bisa diakses lewat
  // subquery, tetapi untuk kesederhanaan penjelajah menganggapnya tanpa id.
  return null;
}

SqliteDatabaseOverview _inspectDatabase(String path) {
  final file = File(path);
  if (!file.existsSync()) {
    throw const SqliteStudioException('Database tidak ditemukan.');
  }
  return _guard(() {
    final db = sqlite3.open(path);
    try {
      final version =
          '${db.select('SELECT sqlite_version()').first.columnAt(0)}';
      int pragmaInt(String pragma) {
        final rows = db.select('PRAGMA $pragma');
        if (rows.isEmpty) {
          return 0;
        }
        final value = rows.first.columnAt(0);
        return value is int ? value : int.tryParse('$value') ?? 0;
      }

      final encodingRows = db.select('PRAGMA encoding');
      final encoding =
          encodingRows.isEmpty ? '' : '${encodingRows.first.columnAt(0)}';
      final schemaRows = db.select(
        "SELECT type, name, tbl_name, sql FROM sqlite_master "
        "WHERE name NOT LIKE 'sqlite_%' "
        "ORDER BY CASE type WHEN 'table' THEN 0 WHEN 'view' THEN 1 "
        "WHEN 'index' THEN 2 ELSE 3 END, name COLLATE NOCASE",
      );
      final objects = <SqliteSchemaObject>[];
      final tables = <SqliteTableSummary>[];
      for (final row in schemaRows) {
        final type = '${row['type']}';
        final name = '${row['name']}';
        final tableName = '${row['tbl_name']}';
        final sql = row['sql'] == null ? null : '${row['sql']}';
        objects.add(
          SqliteSchemaObject(
            type: type,
            name: name,
            tableName: tableName,
            sql: sql,
          ),
        );
        if (type != 'table' && type != 'view') {
          continue;
        }
        var columnCount = 0;
        int? rowCount;
        try {
          columnCount = _readTableColumns(db, name).length;
        } catch (_) {
          columnCount = 0;
        }
        try {
          final countRows =
              db.select('SELECT COUNT(*) FROM ${_quoteIdent(name)}');
          final value = countRows.isEmpty ? null : countRows.first.columnAt(0);
          rowCount = value is int ? value : int.tryParse('$value');
        } catch (_) {
          rowCount = null;
        }
        tables.add(
          SqliteTableSummary(
            name: name,
            isView: type == 'view',
            rowCount: rowCount,
            columnCount: columnCount,
          ),
        );
      }
      return SqliteDatabaseOverview(
        path: path,
        name: _baseName(path),
        sizeBytes: file.existsSync() ? file.lengthSync() : 0,
        sqliteVersion: version,
        pageSize: pragmaInt('page_size'),
        pageCount: pragmaInt('page_count'),
        encoding: encoding,
        tables: tables,
        objects: objects,
      );
    } finally {
      db.dispose();
    }
  });
}

SqliteTablePage _fetchTablePage(
  String path,
  String table, {
  int offset = 0,
  int limit = kSqliteDefaultTablePageSize,
}) {
  if (offset < 0) {
    offset = 0;
  }
  if (limit < 1) {
    limit = kSqliteDefaultTablePageSize;
  }
  if (limit > 1000) {
    limit = 1000;
  }
  final file = File(path);
  if (!file.existsSync()) {
    throw const SqliteStudioException('Database tidak ditemukan.');
  }
  return _guard(() {
    final db = sqlite3.open(path);
    try {
      final found = db.select(
        "SELECT type, name, sql FROM sqlite_master "
        "WHERE name = ? COLLATE NOCASE AND type IN ('table', 'view') LIMIT 1",
        <Object?>[table],
      );
      if (found.isEmpty) {
        throw SqliteStudioException(
          'Tabel "{name}" tidak ditemukan.',
          <String, Object?>{'name': table},
        );
      }
      final type = '${found.first['type']}';
      final canonicalName = '${found.first['name']}';
      final sql = found.first['sql'] == null ? null : '${found.first['sql']}';
      final isView = type == 'view';
      final meta = _readTableColumns(db, canonicalName);
      final rowIdAlias =
          isView ? null : _rowIdAliasFor(canonicalName, meta, sql);
      final primaryKeyColumns = (meta.where((c) => c.primaryKey).toList()
            ..sort((a, b) => a.primaryKeyOrder.compareTo(b.primaryKeyOrder)))
          .map((c) => c.name)
          .toList();

      const sentinel = '__ncode_rowid__';
      final quotedTable = _quoteIdent(canonicalName);
      final orderBy = rowIdAlias != null
          ? 'ORDER BY $rowIdAlias'
          : primaryKeyColumns.isNotEmpty
              ? 'ORDER BY ${primaryKeyColumns.map(_quoteIdent).join(', ')}'
              : '';
      final selectColumns = rowIdAlias != null
          ? '$rowIdAlias AS ${_quoteIdent(sentinel)}, *'
          : '*';
      final sqlText =
          'SELECT $selectColumns FROM $quotedTable $orderBy LIMIT ? OFFSET ?';
      final result = db.select(sqlText, <Object?>[limit, offset]);
      final countRows = db.select('SELECT COUNT(*) FROM $quotedTable');
      final totalValue = countRows.isEmpty ? 0 : countRows.first.columnAt(0);
      final totalRows =
          totalValue is int ? totalValue : int.tryParse('$totalValue') ?? 0;

      final dataColumnNames = <String>[];
      if (result.columnNames.isNotEmpty) {
        for (final name in result.columnNames) {
          if (rowIdAlias != null && name == sentinel) {
            continue;
          }
          dataColumnNames.add(name);
        }
      }
      if (dataColumnNames.isEmpty && meta.isNotEmpty) {
        dataColumnNames.addAll(meta.map((column) => column.name));
      }
      final metaByName = <String, SqliteColumn>{
        for (final column in meta) column.name: column,
      };
      final columns = <SqliteColumn>[
        for (final name in dataColumnNames)
          metaByName[name] ??
              SqliteColumn(
                name: name,
                type: '',
                notNull: false,
                primaryKey: false,
              ),
      ];

      final rows = <SqliteTableRow>[];
      for (final row in result) {
        final values = <Object?>[];
        final raw = row.values;
        var start = 0;
        if (rowIdAlias != null) {
          start = 1;
        }
        for (var i = start; i < raw.length; i++) {
          values.add(raw[i]);
        }
        // Kolom generated bisa tidak ada di meta tetapi tetap dikembalikan `*`.
        while (values.length < columns.length) {
          values.add(null);
        }
        int? rowId;
        if (rowIdAlias != null && raw.isNotEmpty) {
          final value = raw.first;
          rowId = value is int ? value : int.tryParse('$value');
        }
        rows.add(SqliteTableRow(values: values, rowId: rowId));
      }
      return SqliteTablePage(
        table: canonicalName,
        isView: isView,
        editable:
            !isView && (rowIdAlias != null || primaryKeyColumns.isNotEmpty),
        columns: columns,
        rows: rows,
        totalRows: totalRows,
        offset: offset,
        limit: limit,
        rowIdAlias: rowIdAlias,
        primaryKeyColumns: primaryKeyColumns,
      );
    } finally {
      db.dispose();
    }
  });
}

/// Memecah teks SQL menjadi perintah-perintah terpisah tanpa memecah titik
/// koma yang ada di dalam string, identifier, atau komentar.
List<String> splitSqlStatements(String sql) {
  final statements = <String>[];
  final buffer = StringBuffer();
  var i = 0;
  var hasCode = false;
  var quote = '';
  var inLineComment = false;
  var inBlockComment = false;

  void flush() {
    final text = buffer.toString().trim();
    if (hasCode && text.isNotEmpty) {
      statements.add(text);
    }
    buffer.clear();
    hasCode = false;
  }

  while (i < sql.length) {
    final char = sql[i];
    final next = i + 1 < sql.length ? sql[i + 1] : '';
    if (inLineComment) {
      buffer.write(char);
      if (char == '\n') {
        inLineComment = false;
      }
      i++;
      continue;
    }
    if (inBlockComment) {
      buffer.write(char);
      if (char == '*' && next == '/') {
        buffer.write(next);
        inBlockComment = false;
        i += 2;
        continue;
      }
      i++;
      continue;
    }
    if (quote.isNotEmpty) {
      buffer.write(char);
      if (quote == '[') {
        if (char == ']') {
          quote = '';
        }
        i++;
        continue;
      }
      if (char == quote) {
        if (next == quote) {
          buffer.write(next);
          i += 2;
          continue;
        }
        quote = '';
      }
      i++;
      continue;
    }
    if (char == '-' && next == '-') {
      buffer.write(char);
      buffer.write(next);
      inLineComment = true;
      i += 2;
      continue;
    }
    if (char == '/' && next == '*') {
      buffer.write(char);
      buffer.write(next);
      inBlockComment = true;
      i += 2;
      continue;
    }
    if (char == "'" || char == '"' || char == '`') {
      quote = char;
      buffer.write(char);
      hasCode = true;
      i++;
      continue;
    }
    if (char == '[') {
      quote = '[';
      buffer.write(char);
      hasCode = true;
      i++;
      continue;
    }
    if (char == ';') {
      flush();
      i++;
      continue;
    }
    if (char == ' ' || char == '\t' || char == '\r' || char == '\n') {
      buffer.write(char);
      i++;
      continue;
    }
    hasCode = true;
    buffer.write(char);
    i++;
  }
  flush();
  return statements;
}

SqliteQueryResult _executeSql(
  String path,
  String sql, {
  int maxRows = kSqliteDefaultQueryLimit,
}) {
  if (maxRows < 1) {
    maxRows = kSqliteDefaultQueryLimit;
  }
  final file = File(path);
  if (!file.existsSync()) {
    throw const SqliteStudioException('Database tidak ditemukan.');
  }
  final statements = splitSqlStatements(sql);
  if (statements.isEmpty) {
    throw const SqliteStudioException(
      'Tidak ada perintah SQL untuk dijalankan.',
    );
  }
  final stopwatch = Stopwatch()..start();
  return _guard(() {
    final db = sqlite3.open(path);
    try {
      List<String> columns = const <String>[];
      List<List<Object?>> rows = const <List<Object?>>[];
      var truncated = false;
      var affectedRows = 0;
      var lastInsertRowId = db.lastInsertRowId;

      for (final statement in statements) {
        final prepared = db.prepare(statement);
        try {
          final cursor = prepared.selectCursor();
          final statementRows = <List<Object?>>[];
          var moved = false;
          var hasColumns = false;
          var statementColumns = const <String>[];
          while (cursor.moveNext()) {
            if (!moved) {
              moved = true;
              statementColumns = List<String>.of(cursor.columnNames);
              hasColumns = statementColumns.isNotEmpty;
            }
            if (statementRows.length >= maxRows) {
              truncated = true;
              if (!hasColumns) {
                statementColumns = List<String>.of(cursor.columnNames);
                hasColumns = statementColumns.isNotEmpty;
              }
              break;
            }
            statementRows.add(List<Object?>.of(cursor.current.values));
          }
          if (!moved) {
            statementColumns = List<String>.of(cursor.columnNames);
            hasColumns = statementColumns.isNotEmpty;
          }
          if (!prepared.isReadOnly) {
            affectedRows += db.updatedRows;
          }
          lastInsertRowId = db.lastInsertRowId;
          if (hasColumns) {
            columns = statementColumns;
            rows = statementRows;
            truncated = truncated && statementRows.length >= maxRows;
          } else {
            truncated = false;
          }
        } finally {
          prepared.dispose();
        }
      }
      stopwatch.stop();
      return SqliteQueryResult(
        columns: columns,
        rows: rows,
        truncated: truncated,
        affectedRows: affectedRows,
        statementCount: statements.length,
        maxRows: maxRows,
        elapsedMs: stopwatch.elapsedMilliseconds,
        lastInsertRowId: lastInsertRowId,
      );
    } finally {
      db.dispose();
    }
  });
}

({String type, String name}) _findTable(
  Database db,
  String table, {
  bool requireTable = false,
}) {
  final found = db.select(
    "SELECT type, name FROM sqlite_master "
    "WHERE name = ? COLLATE NOCASE AND type IN ('table', 'view') LIMIT 1",
    <Object?>[table],
  );
  if (found.isEmpty) {
    throw SqliteStudioException(
      'Tabel "{name}" tidak ditemukan.',
      <String, Object?>{'name': table},
    );
  }
  final type = '${found.first['type']}';
  final name = '${found.first['name']}';
  if (requireTable && type != 'table') {
    throw const SqliteStudioException(
      'Tampilan (view) hanya bisa dibaca, tidak bisa diubah.',
    );
  }
  return (type: type, name: name);
}

String _rowIdExpression(String? alias) {
  if (alias == 'rowid' || alias == '_rowid_' || alias == 'oid') {
    return alias!;
  }
  throw const SqliteStudioException('Rowid tabel tidak dikenali.');
}

String _whereClause({
  required String? rowIdAlias,
  required int? rowId,
  required Map<String, Object?>? primaryKey,
}) {
  if (rowIdAlias != null && rowId != null) {
    return 'WHERE ${_rowIdExpression(rowIdAlias)} = ?';
  }
  if (primaryKey != null && primaryKey.isNotEmpty) {
    final parts = <String>[];
    for (final name in primaryKey.keys) {
      parts.add('${_quoteIdent(name)} = ?');
    }
    return 'WHERE ${parts.join(' AND ')}';
  }
  throw const SqliteStudioException('Identitas baris tidak lengkap.');
}

List<Object?> _whereArgs({
  required String? rowIdAlias,
  required int? rowId,
  required Map<String, Object?>? primaryKey,
}) {
  if (rowIdAlias != null && rowId != null) {
    return <Object?>[rowId];
  }
  if (primaryKey != null && primaryKey.isNotEmpty) {
    return primaryKey.values.toList();
  }
  return const <Object?>[];
}

int _insertRow(
  String path,
  String table,
  Map<String, Object?> values,
) {
  final file = File(path);
  if (!file.existsSync()) {
    throw const SqliteStudioException('Database tidak ditemukan.');
  }
  return _guard(() {
    final db = sqlite3.open(path);
    try {
      final target = _findTable(db, table, requireTable: true);
      final quoted = _quoteIdent(target.name);
      if (values.isEmpty) {
        db.execute('INSERT INTO $quoted DEFAULT VALUES');
      } else {
        final columns = values.keys.map(_quoteIdent).join(', ');
        final placeholders = List<String>.filled(values.length, '?').join(', ');
        db.execute(
          'INSERT INTO $quoted ($columns) VALUES ($placeholders)',
          values.values.toList(),
        );
      }
      return db.lastInsertRowId;
    } finally {
      db.dispose();
    }
  });
}

int _updateRow(
  String path,
  String table, {
  required Map<String, Object?> values,
  String? rowIdAlias,
  int? rowId,
  Map<String, Object?>? primaryKey,
}) {
  final file = File(path);
  if (!file.existsSync()) {
    throw const SqliteStudioException('Database tidak ditemukan.');
  }
  return _guard(() {
    final db = sqlite3.open(path);
    try {
      final target = _findTable(db, table, requireTable: true);
      final where = _whereClause(
        rowIdAlias: rowIdAlias,
        rowId: rowId,
        primaryKey: primaryKey,
      );
      if (values.isEmpty) {
        return 0;
      }
      final assignments =
          values.keys.map((name) => '${_quoteIdent(name)} = ?').join(', ');
      final args = <Object?>[
        ...values.values,
        ..._whereArgs(
          rowIdAlias: rowIdAlias,
          rowId: rowId,
          primaryKey: primaryKey,
        ),
      ];
      db.execute(
        'UPDATE ${_quoteIdent(target.name)} SET $assignments $where',
        args,
      );
      return db.updatedRows;
    } finally {
      db.dispose();
    }
  });
}

int _deleteRow(
  String path,
  String table, {
  String? rowIdAlias,
  int? rowId,
  Map<String, Object?>? primaryKey,
}) {
  final file = File(path);
  if (!file.existsSync()) {
    throw const SqliteStudioException('Database tidak ditemukan.');
  }
  return _guard(() {
    final db = sqlite3.open(path);
    try {
      final target = _findTable(db, table, requireTable: true);
      final where = _whereClause(
        rowIdAlias: rowIdAlias,
        rowId: rowId,
        primaryKey: primaryKey,
      );
      final args = _whereArgs(
        rowIdAlias: rowIdAlias,
        rowId: rowId,
        primaryKey: primaryKey,
      );
      db.execute('DELETE FROM ${_quoteIdent(target.name)} $where', args);
      return db.updatedRows;
    } finally {
      db.dispose();
    }
  });
}

String _csvEscape(String value) {
  if (value.contains(',') ||
      value.contains('"') ||
      value.contains('\n') ||
      value.contains('\r')) {
    return '"${value.replaceAll('"', '""')}"';
  }
  return value;
}

String _cellToCsv(Object? value) {
  if (value == null) {
    return '';
  }
  if (value is Uint8List) {
    final buffer = StringBuffer('X\'');
    for (final byte in value) {
      buffer.write(byte.toRadixString(16).padLeft(2, '0').toUpperCase());
    }
    buffer.write('\'');
    return buffer.toString();
  }
  return _csvEscape('$value');
}

/// Mengubah hasil query menjadi CSV (pemisah koma, RFC 4180).
String sqliteResultToCsv(SqliteQueryResult result) {
  final lines = <String>[
    result.columns.map(_csvEscape).join(','),
    for (final row in result.rows) row.map(_cellToCsv).join(','),
  ];
  return lines.join('\r\n');
}

String _sqlLiteral(Object? value) {
  if (value == null) {
    return 'NULL';
  }
  if (value is int || value is double) {
    return '$value';
  }
  if (value is Uint8List) {
    final buffer = StringBuffer("X'");
    for (final byte in value) {
      buffer.write(byte.toRadixString(16).padLeft(2, '0').toUpperCase());
    }
    buffer.write("'");
    return buffer.toString();
  }
  return "'${'$value'.replaceAll("'", "''")}'";
}

/// Mengubah hasil query menjadi array objek JSON (BLOB ditulis base64).
String sqliteResultToJson(SqliteQueryResult result) {
  final rows = <Map<String, Object?>>[];
  for (final row in result.rows) {
    final map = <String, Object?>{};
    for (var i = 0; i < result.columns.length; i++) {
      final value = i < row.length ? row[i] : null;
      map[result.columns[i]] = value is Uint8List ? base64Encode(value) : value;
    }
    rows.add(map);
  }
  return const JsonEncoder.withIndent('  ').convert(rows);
}

/// Mengubah hasil query menjadi pernyataan `INSERT INTO` SQL.
///
/// Nama tabel bawaan `hasil_query` karena hasil query tidak menyimpan nama
/// tabel sumbernya.
String sqliteResultToSqlInserts(
  SqliteQueryResult result, {
  String table = 'hasil_query',
}) {
  final columns = result.columns.map(_quoteIdent).join(', ');
  final lines = <String>[];
  for (final row in result.rows) {
    final values = <String>[
      for (var i = 0; i < result.columns.length; i++)
        _sqlLiteral(i < row.length ? row[i] : null),
    ];
    lines.add(
      'INSERT INTO ${_quoteIdent(table)} ($columns) '
      'VALUES (${values.join(', ')});',
    );
  }
  return lines.join('\n');
}

/// Format ekspor hasil query yang didukung SQLite Studio.
const List<String> kSqliteExportFormats = <String>['csv', 'json', 'sql'];

/// Isi file untuk satu format ekspor hasil query.
String sqliteQueryExportContent(SqliteQueryResult result, String format) {
  switch (format) {
    case 'csv':
      return sqliteResultToCsv(result);
    case 'json':
      return sqliteResultToJson(result);
    case 'sql':
      return sqliteResultToSqlInserts(result);
    default:
      throw SqliteStudioException(
        'Format ekspor tidak dikenal: {format}',
        <String, Object?>{'format': format},
      );
  }
}

String _exportDirectory(String path) {
  final normalized = path.replaceAll('\\', '/');
  final slash = normalized.lastIndexOf('/');
  if (slash < 0) {
    return '.';
  }
  if (slash == 0) {
    return '/';
  }
  return normalized.substring(0, slash);
}

String _baseNameWithoutExtension(String path) {
  final normalized = path.replaceAll('\\', '/');
  final slash = normalized.lastIndexOf('/');
  var name = normalized.substring(slash + 1);
  final dot = name.lastIndexOf('.');
  if (dot > 0) {
    name = name.substring(0, dot);
  }
  return name.isEmpty ? 'database' : name;
}

/// Menulis hasil query ke file di folder yang sama dengan database.
///
/// Nama file memakai akhiran `-hasil.<format>`; kalau sudah ada, diberi
/// nomor `(1)`, `(2)`, dan seterusnya supaya tidak menimpa file pengguna.
String writeSqliteQueryExportSync({
  required String databasePath,
  required SqliteQueryResult result,
  required String format,
}) {
  if (!File(databasePath).existsSync()) {
    throw const SqliteStudioException('Database tidak ditemukan.');
  }
  final content = sqliteQueryExportContent(result, format);
  final directory = _exportDirectory(databasePath);
  final base = _baseNameWithoutExtension(databasePath);
  final separator = directory == '/' ? '' : '/';
  var candidate = '$directory$separator$base-hasil.$format';
  var counter = 1;
  while (File(candidate).existsSync()) {
    candidate = '$directory$separator$base-hasil($counter).$format';
    counter++;
  }
  try {
    File(candidate).writeAsStringSync(content, flush: true);
  } on FileSystemException catch (error) {
    throw SqliteStudioException(
      'Gagal menulis file ekspor: {error}',
      <String, Object?>{'error': error.message},
    );
  }
  return candidate;
}

/// Format nilai sel untuk ditampilkan di grid.
String formatSqliteValue(Object? value, {int maxLength = 200}) {
  String text;
  if (value == null) {
    return 'NULL';
  } else if (value is Uint8List) {
    text = '<BLOB ${value.length} B>';
  } else if (value is String) {
    text = value
        .replaceAll('\r\n', ' ')
        .replaceAll('\n', ' ')
        .replaceAll('\r', ' ');
  } else {
    text = '$value';
  }
  if (text.length > maxLength) {
    return '${text.substring(0, maxLength)}…';
  }
  return text;
}

// ---------------------------------------------------------------------------
// API publik yang sinkron (dipakai langsung oleh test dan service isolate).
// ---------------------------------------------------------------------------

List<SqliteDatabaseFile> scanSqliteDatabasesSync(String rootPath) {
  final root = Directory(rootPath);
  if (!root.existsSync()) {
    return const <SqliteDatabaseFile>[];
  }
  final found = <SqliteDatabaseFile>[];
  List<int> headerOf(File file) {
    try {
      final raf = file.openSync();
      try {
        return raf.readSync(16);
      } finally {
        raf.closeSync();
      }
    } catch (_) {
      return const <int>[];
    }
  }

  void walk(Directory directory, String relative) {
    List<FileSystemEntity> children;
    try {
      children = directory.listSync(followLinks: false);
    } catch (_) {
      return;
    }
    for (final entity in children) {
      final name = _baseName(entity.path);
      if (name.startsWith('.impor-') || name.startsWith('.ncode-')) {
        continue;
      }
      final childRelative = relative.isEmpty ? name : '$relative/$name';
      if (entity is Directory) {
        if (_skippedDatabaseFolders.contains(name) || name.startsWith('.')) {
          continue;
        }
        walk(entity, childRelative);
      } else if (entity is File && hasSqliteExtension(name)) {
        final header = headerOf(entity);
        if (header.length < 16) {
          continue;
        }
        var valid = true;
        for (var i = 0; i < 16; i++) {
          if (header[i] != _sqliteHeader[i]) {
            valid = false;
            break;
          }
        }
        if (!valid) {
          continue;
        }
        int size;
        try {
          size = entity.lengthSync();
        } catch (_) {
          size = 0;
        }
        found.add(
          SqliteDatabaseFile(
            path: entity.path,
            name: name,
            relativePath: childRelative,
            sizeBytes: size,
          ),
        );
      }
    }
  }

  walk(root, '');
  found.sort(
    (a, b) => a.relativePath.toLowerCase().compareTo(
          b.relativePath.toLowerCase(),
        ),
  );
  return found;
}

SqliteDatabaseOverview inspectSqliteDatabase(String path) =>
    _inspectDatabase(path);

SqliteTablePage fetchSqliteTablePage(
  String path,
  String table, {
  int offset = 0,
  int limit = kSqliteDefaultTablePageSize,
}) =>
    _fetchTablePage(path, table, offset: offset, limit: limit);

SqliteQueryResult executeSqliteQuery(
  String path,
  String sql, {
  int maxRows = kSqliteDefaultQueryLimit,
}) =>
    _executeSql(path, sql, maxRows: maxRows);

int insertSqliteRow(String path, String table, Map<String, Object?> values) =>
    _insertRow(path, table, values);

int updateSqliteRow(
  String path,
  String table, {
  required Map<String, Object?> values,
  String? rowIdAlias,
  int? rowId,
  Map<String, Object?>? primaryKey,
}) =>
    _updateRow(
      path,
      table,
      values: values,
      rowIdAlias: rowIdAlias,
      rowId: rowId,
      primaryKey: primaryKey,
    );

int deleteSqliteRow(
  String path,
  String table, {
  String? rowIdAlias,
  int? rowId,
  Map<String, Object?>? primaryKey,
}) =>
    _deleteRow(
      path,
      table,
      rowIdAlias: rowIdAlias,
      rowId: rowId,
      primaryKey: primaryKey,
    );
