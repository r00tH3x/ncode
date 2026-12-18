import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../core/workspace_registry.dart';

/// Menyimpan daftar tab yang terbuka supaya bisa dipulihkan saat aplikasi
/// dibuka kembali. Tab disimpan terpisah untuk setiap proyek.
class SessionStore {
  // Kunci lama (sebelum multi-proyek) dipakai sebagai cadangan untuk proyek
  // bawaan, sehingga tab pengguna lama tetap dipulihkan setelah pembaruan.
  static const String _legacyTabsKey = 'session_tabs_v1';
  static const String _legacyActiveKey = 'session_active_v1';

  static String tabsKey(String workspaceId) => 'session_tabs_v2_$workspaceId';

  static String activeKey(String workspaceId) =>
      'session_active_v2_$workspaceId';

  static String cursorsKey(String workspaceId) =>
      'session_cursors_v1_$workspaceId';

  static String scrollsKey(String workspaceId) =>
      'session_scrolls_v1_$workspaceId';

  Future<List<String>> loadTabs(
    String workspaceId, {
    bool fallbackLegacy = false,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final scoped = prefs.getStringList(tabsKey(workspaceId));
    if (scoped != null) {
      return scoped;
    }
    if (fallbackLegacy && workspaceId == kDefaultWorkspaceId) {
      return prefs.getStringList(_legacyTabsKey) ?? const <String>[];
    }
    return const <String>[];
  }

  Future<int> loadActiveIndex(
    String workspaceId, {
    bool fallbackLegacy = false,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final scoped = prefs.getInt(activeKey(workspaceId));
    if (scoped != null) {
      return scoped;
    }
    if (fallbackLegacy && workspaceId == kDefaultWorkspaceId) {
      return prefs.getInt(_legacyActiveKey) ?? 0;
    }
    return 0;
  }

  /// Offset kursor per tab (path file → offset karakter).
  Future<Map<String, int>> loadCursors(String workspaceId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(cursorsKey(workspaceId));
    if (raw == null || raw.isEmpty) {
      return const <String, int>{};
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        return const <String, int>{};
      }
      final result = <String, int>{};
      decoded.forEach((key, value) {
        if (key is String && value is int && value >= 0) {
          result[key] = value;
        }
      });
      return result;
    } catch (_) {
      return const <String, int>{};
    }
  }

  /// Offset scroll vertikal per tab (path file → piksel).
  Future<Map<String, double>> loadScrolls(String workspaceId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(scrollsKey(workspaceId));
    if (raw == null || raw.isEmpty) {
      return const <String, double>{};
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        return const <String, double>{};
      }
      final result = <String, double>{};
      decoded.forEach((key, value) {
        if (key is String && value is num && value.isFinite && value >= 0) {
          result[key] = value.toDouble();
        }
      });
      return result;
    } catch (_) {
      return const <String, double>{};
    }
  }

  Future<void> save({
    required String workspaceId,
    required List<String> tabs,
    required int activeIndex,
    Map<String, int> cursors = const <String, int>{},
    Map<String, double> scrolls = const <String, double>{},
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(tabsKey(workspaceId), tabs);
    await prefs.setInt(activeKey(workspaceId), activeIndex);
    await prefs.setString(cursorsKey(workspaceId), jsonEncode(cursors));
    await prefs.setString(scrollsKey(workspaceId), jsonEncode(scrolls));
  }

  /// Menghapus sesi sebuah proyek yang sudah dihapus permanen.
  Future<void> clearWorkspace(String workspaceId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(tabsKey(workspaceId));
    await prefs.remove(activeKey(workspaceId));
    await prefs.remove(cursorsKey(workspaceId));
    await prefs.remove(scrollsKey(workspaceId));
  }

  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_legacyTabsKey);
    await prefs.remove(_legacyActiveKey);
  }
}
