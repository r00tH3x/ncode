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

  Future<void> save({
    required String workspaceId,
    required List<String> tabs,
    required int activeIndex,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(tabsKey(workspaceId), tabs);
    await prefs.setInt(activeKey(workspaceId), activeIndex);
  }

  /// Menghapus sesi sebuah proyek yang sudah dihapus permanen.
  Future<void> clearWorkspace(String workspaceId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(tabsKey(workspaceId));
    await prefs.remove(activeKey(workspaceId));
  }

  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_legacyTabsKey);
    await prefs.remove(_legacyActiveKey);
  }
}
