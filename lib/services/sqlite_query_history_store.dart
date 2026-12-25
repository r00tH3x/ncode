import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Menyimpan riwayat query SQL per database di SharedPreferences.
///
/// Kunci memakai base64 URL dari path database supaya aman dipakai sebagai
/// nama preferensi. Entri terbaru ada di akhir daftar.
class SqliteQueryHistoryStore {
  const SqliteQueryHistoryStore({this.maxEntries = 50});

  static const String _keyPrefix = 'sqlite_query_history_v1:';

  final int maxEntries;

  String _keyFor(String databasePath) {
    final normalized = databasePath.replaceAll('\\', '/');
    final encoded =
        base64Url.encode(utf8.encode(normalized)).replaceAll('=', '');
    return '$_keyPrefix$encoded';
  }

  Future<List<String>> load(String databasePath) async {
    final normalized = databasePath.trim();
    if (normalized.isEmpty) {
      return const <String>[];
    }
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getStringList(_keyFor(normalized));
    if (stored == null) {
      return const <String>[];
    }
    final result = <String>[];
    for (final entry in stored) {
      final value = entry.trim();
      if (value.isEmpty || result.contains(value)) {
        continue;
      }
      result.add(value);
    }
    if (result.length > maxEntries) {
      return List<String>.unmodifiable(
        result.sublist(result.length - maxEntries),
      );
    }
    return List<String>.unmodifiable(result);
  }

  Future<void> save(String databasePath, List<String> entries) async {
    final normalized = databasePath.trim();
    if (normalized.isEmpty) {
      return;
    }
    final trimmed = entries.length > maxEntries
        ? entries.sublist(entries.length - maxEntries)
        : entries;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_keyFor(normalized), trimmed);
  }
}
