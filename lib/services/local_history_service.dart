import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../core/file_utils.dart';

class HistorySnapshot {
  const HistorySnapshot({
    required this.file,
    required this.createdAt,
    required this.size,
  });

  final File file;
  final DateTime createdAt;
  final int size;
}

/// Menyimpan salinan file secara berkala supaya bisa dipulihkan.
///
/// Riwayat disimpan di folder support aplikasi, bukan di workspace, supaya
/// tidak ikut terbawa saat proyek diekspor.
class LocalHistoryService {
  static const int maxPerFile = 20;
  static const Duration minInterval = Duration(seconds: 45);

  Directory? _root;
  final Map<String, DateTime> _lastRecorded = <String, DateTime>{};

  Future<void> initialize() async {
    final support = await getApplicationSupportDirectory();
    final directory = Directory('${support.path}/history');
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }
    _root = directory;
  }

  /// Mencatat snapshot kalau sudah lewat [minInterval] sejak snapshot terakhir.
  ///
  /// [force] dipakai untuk perubahan massal (mis. rename simbol) supaya
  /// kondisi sebelum perubahan selalu bisa dipulihkan.
  Future<void> record(String path, String text, {bool force = false}) async {
    final root = _root;
    if (root == null || text.isEmpty) {
      return;
    }

    final now = DateTime.now();
    final last = _lastRecorded[path];
    if (!force && last != null && now.difference(last) < minInterval) {
      return;
    }
    _lastRecorded[path] = now;

    try {
      final directory = Directory('${root.path}/${_keyFor(path)}');
      await directory.create(recursive: true);

      final file = File(
        '${directory.path}/${now.millisecondsSinceEpoch.toString().padLeft(13, '0')}.txt',
      );
      await file.writeAsString(text, flush: true);

      final entries = await _filesIn(directory);
      if (entries.length > maxPerFile) {
        entries.sort((a, b) => a.path.compareTo(b.path));
        for (final old in entries.take(entries.length - maxPerFile)) {
          try {
            await old.delete();
          } catch (_) {
            // Abaikan file yang gagal dihapus.
          }
        }
      }
    } catch (error) {
      debugPrint('Gagal mencatat riwayat $path: $error');
    }
  }

  Future<List<HistorySnapshot>> list(String path) async {
    final root = _root;
    if (root == null) {
      return const <HistorySnapshot>[];
    }
    final directory = Directory('${root.path}/${_keyFor(path)}');
    final files = await _filesIn(directory);
    final snapshots = <HistorySnapshot>[];
    for (final file in files) {
      final name = baseNameOf(file.path);
      final millis = int.tryParse(name.replaceAll('.txt', ''));
      final stat = await file.stat();
      snapshots.add(
        HistorySnapshot(
          file: file,
          createdAt: millis == null
              ? stat.modified
              : DateTime.fromMillisecondsSinceEpoch(millis),
          size: stat.size,
        ),
      );
    }
    snapshots.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return snapshots;
  }

  Future<String> read(HistorySnapshot snapshot) => snapshot.file.readAsString();

  Future<void> clear(String path) async {
    final root = _root;
    if (root == null) {
      return;
    }
    final directory = Directory('${root.path}/${_keyFor(path)}');
    if (await directory.exists()) {
      await directory.delete(recursive: true);
    }
    _lastRecorded.remove(path);
  }

  Future<List<File>> _filesIn(Directory directory) async {
    if (!await directory.exists()) {
      return <File>[];
    }
    final files = <File>[];
    await for (final entity in directory.list()) {
      if (entity is File) {
        files.add(entity);
      }
    }
    return files;
  }

  String _keyFor(String path) {
    final name = baseNameOf(path)
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_')
        .replaceAll(RegExp(r'^\.+'), '');
    var hash = 0x811c9dc5;
    for (final unit in path.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return '${name.isEmpty ? 'file' : name}-${hash.toRadixString(16)}';
  }
}
