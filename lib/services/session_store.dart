import 'package:shared_preferences/shared_preferences.dart';

/// Menyimpan daftar tab yang terbuka supaya bisa dipulihkan saat aplikasi
/// dibuka kembali.
class SessionStore {
  static const String _tabsKey = 'session_tabs_v1';
  static const String _activeKey = 'session_active_v1';

  Future<List<String>> loadTabs() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(_tabsKey) ?? const <String>[];
  }

  Future<int> loadActiveIndex() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_activeKey) ?? 0;
  }

  Future<void> save({
    required List<String> tabs,
    required int activeIndex,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_tabsKey, tabs);
    await prefs.setInt(_activeKey, activeIndex);
  }

  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tabsKey);
    await prefs.remove(_activeKey);
  }
}
