import 'dart:async';
import 'dart:isolate';

import '../core/sqlite_studio.dart';

/// Menjalankan operasi SQLite di isolate terpisah supaya query berat atau
/// database besar tidak membekukan UI.
class SqliteStudioService {
  const SqliteStudioService._();

  static Future<T> _run<T>(FutureOr<T> Function() task) => Isolate.run(task);

  static Future<List<SqliteDatabaseFile>> scanDatabases(String rootPath) {
    return _run(() => scanSqliteDatabasesSync(rootPath));
  }

  static Future<void> createDatabase(String path) {
    return _run(() => createSqliteDatabase(path));
  }

  static Future<String> importDatabase({
    required String sourcePath,
    required String targetDir,
  }) {
    return _run(
      () => importSqliteDatabase(
        sourcePath: sourcePath,
        targetDir: targetDir,
      ),
    );
  }

  static Future<void> deleteDatabase(String path) {
    return _run(() => deleteSqliteDatabase(path));
  }

  static Future<SqliteDatabaseOverview> inspectDatabase(String path) {
    return _run(() => inspectSqliteDatabase(path));
  }

  static Future<SqliteTablePage> tablePage(
    String path,
    String table, {
    int offset = 0,
    int limit = kSqliteDefaultTablePageSize,
  }) {
    return _run(
      () => fetchSqliteTablePage(
        path,
        table,
        offset: offset,
        limit: limit,
      ),
    );
  }

  static Future<SqliteQueryResult> runQuery(
    String path,
    String sql, {
    int maxRows = kSqliteDefaultQueryLimit,
  }) {
    return _run(() => executeSqliteQuery(path, sql, maxRows: maxRows));
  }

  static Future<String> exportQueryResult({
    required String databasePath,
    required SqliteQueryResult result,
    required String format,
  }) {
    return _run(
      () => writeSqliteQueryExportSync(
        databasePath: databasePath,
        result: result,
        format: format,
      ),
    );
  }

  static Future<int> insertRow(
    String path,
    String table,
    Map<String, Object?> values,
  ) {
    return _run(() => insertSqliteRow(path, table, values));
  }

  static Future<int> updateRow(
    String path,
    String table, {
    required Map<String, Object?> values,
    String? rowIdAlias,
    int? rowId,
    Map<String, Object?>? primaryKey,
  }) {
    return _run(
      () => updateSqliteRow(
        path,
        table,
        values: values,
        rowIdAlias: rowIdAlias,
        rowId: rowId,
        primaryKey: primaryKey,
      ),
    );
  }

  static Future<int> deleteRow(
    String path,
    String table, {
    String? rowIdAlias,
    int? rowId,
    Map<String, Object?>? primaryKey,
  }) {
    return _run(
      () => deleteSqliteRow(
        path,
        table,
        rowIdAlias: rowIdAlias,
        rowId: rowId,
        primaryKey: primaryKey,
      ),
    );
  }
}
