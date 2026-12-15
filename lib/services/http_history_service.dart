import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/http_history.dart';

/// Menyimpan riwayat request HTTP di preferensi privat aplikasi.
///
/// Entri yang masuk sudah disamarkan dari nilai rahasia environment sebelum
/// disimpan; body dibatasi ukurannya supaya daftar riwayat tetap ringan.
class HttpHistoryService extends ChangeNotifier {
  static const String _historyKey = 'http_history_v1';

  SharedPreferences? _prefs;
  List<HttpHistoryEntry> _entries = const <HttpHistoryEntry>[];
  bool _loaded = false;

  List<HttpHistoryEntry> get entries =>
      List<HttpHistoryEntry>.unmodifiable(_entries);

  bool get isLoaded => _loaded;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _prefs = prefs;
    _entries = decodeHttpHistory(prefs.getString(_historyKey));
    _loaded = true;
    notifyListeners();
  }

  Future<void> add(HttpHistoryEntry entry) async {
    final next = <HttpHistoryEntry>[
      entry,
      ..._entries.where((item) => item.id != entry.id),
    ];
    _entries = next.take(kHttpHistoryMaxEntries).toList();
    notifyListeners();
    await _persist();
  }

  Future<void> remove(String id) async {
    final next = _entries.where((entry) => entry.id != id).toList();
    if (next.length == _entries.length) {
      return;
    }
    _entries = next;
    notifyListeners();
    await _persist();
  }

  Future<void> clear() async {
    if (_entries.isEmpty) {
      return;
    }
    _entries = const <HttpHistoryEntry>[];
    notifyListeners();
    await _persist();
  }

  Future<void> _persist() async {
    final prefs = _prefs;
    if (prefs == null) {
      return;
    }
    await prefs.setString(_historyKey, encodeHttpHistory(_entries));
  }
}
