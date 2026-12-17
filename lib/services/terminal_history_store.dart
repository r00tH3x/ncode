import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Menyimpan riwayat perintah terminal per folder proyek.
///
/// Riwayat disimpan di SharedPreferences dengan kunci yang aman (base64 URL
/// dari path proyek) sehingga tetap ada setelah aplikasi ditutup.
class TerminalHistoryStore {
  const TerminalHistoryStore({this.maxEntries = 200});

  static const String _keyPrefix = 'terminal_history_v1:';

  final int maxEntries;

  String _keyFor(String projectRoot) {
    final normalized = projectRoot.replaceAll('\\', '/');
    final bytes = utf8.encode(normalized);
    final encoded = base64Url.encode(bytes).replaceAll('=', '');
    return '$_keyPrefix$encoded';
  }

  Future<List<String>> load(String projectRoot) async {
    final normalized = projectRoot.trim();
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
      if (value.isEmpty) {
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

  Future<void> save(String projectRoot, List<String> entries) async {
    final normalized = projectRoot.trim();
    if (normalized.isEmpty) {
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    final trimmed = entries.length > maxEntries
        ? entries.sublist(entries.length - maxEntries)
        : entries;
    await prefs.setStringList(_keyFor(normalized), trimmed);
  }
}
