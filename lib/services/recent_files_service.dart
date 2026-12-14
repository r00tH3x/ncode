import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/recent_files.dart';

/// Menyimpan daftar file yang terakhir dibuka ("Terakhir dibuka").
class RecentFilesService extends ChangeNotifier {
  static const String _key = 'recent_files_v1';
  static const int maxEntries = 20;

  List<RecentFile> _files = const <RecentFile>[];
  SharedPreferences? _prefs;
  bool _loaded = false;

  List<RecentFile> get files => _files;

  bool get isEmpty => _files.isEmpty;

  Future<void> load() async {
    if (_loaded) {
      return;
    }
    _loaded = true;
    final prefs = await SharedPreferences.getInstance();
    _prefs = prefs;
    final stored = decodeRecentFiles(prefs.getString(_key));
    // Buang entri yang filenya sudah tidak ada supaya daftar tidak berisi
    // tombol mati.
    final alive = <RecentFile>[];
    for (final entry in stored) {
      try {
        if (await File(entry.path).exists()) {
          alive.add(entry);
        }
      } catch (_) {
        // Abaikan path yang tidak bisa diperiksa.
      }
    }
    _files = alive;
    if (alive.length != stored.length) {
      unawaited(_persist());
    }
    notifyListeners();
  }

  Future<void> record(String path, {DateTime? now}) async {
    if (path.isEmpty) {
      return;
    }
    _files = mergeRecentFiles(
      _files,
      path,
      now ?? DateTime.now(),
      max: maxEntries,
    );
    notifyListeners();
    await _persist();
  }

  Future<void> remove(String path) async {
    final next = _files.where((entry) => entry.path != path).toList();
    if (next.length == _files.length) {
      return;
    }
    _files = next;
    notifyListeners();
    await _persist();
  }

  Future<void> clear() async {
    if (_files.isEmpty) {
      return;
    }
    _files = const <RecentFile>[];
    notifyListeners();
    await _persist();
  }

  Future<void> _persist() async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      _prefs = prefs;
      await prefs.setString(_key, encodeRecentFiles(_files));
    } catch (error) {
      debugPrint('Gagal menyimpan riwayat file: $error');
    }
  }
}
