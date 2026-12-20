import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../core/project_index.dart';
import 'workspace_service.dart';

/// Menjaga [ProjectIndex] tetap mengikuti isi proyek aktif.
///
/// Pemindaian dibatasi jumlah file, ukuran per file, dan total byte supaya
/// proyek besar tidak membuat aplikasi berat. Perubahan workspace memicu
/// pemindaian ulang dengan debounce; penyimpanan dari editor memperbarui
/// satu file saja.
class ProjectIndexService extends ChangeNotifier {
  ProjectIndexService({required this.workspace})
      : _rootPath = workspace.rootPath {
    workspace.addListener(_onWorkspaceChanged);
  }

  static const int maxIndexedFiles = 600;
  static const int maxIndexedFileBytes = 512 * 1024;
  static const int maxIndexedTotalBytes = 8 * 1024 * 1024;

  final WorkspaceService workspace;

  ProjectIndex _index = ProjectIndex.empty();
  String _rootPath;
  Timer? _timer;
  int _generation = 0;
  bool _ready = false;
  bool _disposed = false;

  ProjectIndex get index => _index;

  bool get isReady => _ready;

  String get rootPath => _rootPath;

  /// Path relatif proyek (dengan `/`) untuk file absolut, atau `null`.
  String? relativePathFor(String absolutePath) {
    if (_rootPath.isEmpty) {
      return null;
    }
    return projectRelativePath(_rootPath, absolutePath);
  }

  /// Memulai pemindaian awal tanpa menunggu.
  void start() {
    scheduleRefresh(Duration.zero);
  }

  void scheduleRefresh([
    Duration delay = const Duration(milliseconds: 250),
  ]) {
    if (_disposed) {
      return;
    }
    _timer?.cancel();
    _timer = Timer(delay, () {
      unawaited(refresh());
    });
  }

  void _onWorkspaceChanged() {
    if (_disposed) {
      return;
    }
    final nextRoot = workspace.rootPath;
    if (nextRoot != _rootPath) {
      _rootPath = nextRoot;
      _index = ProjectIndex.empty();
      _ready = false;
      _generation++;
      notifyListeners();
    }
    if (!workspace.isBusy) {
      scheduleRefresh();
    }
  }

  /// Memindai ulang seluruh file semantik di proyek aktif.
  Future<void> refresh() async {
    final generation = ++_generation;
    final root = _rootPath;
    if (root.isEmpty) {
      _index = ProjectIndex.empty();
      _ready = true;
      if (!_disposed) {
        notifyListeners();
      }
      return;
    }

    final entries = workspace.allFiles;
    final paths = <String>[];
    final files = <FileIndex>[];
    var totalBytes = 0;

    for (final entry in entries) {
      final relative = entry.relativePath.replaceAll('\\', '/');
      if (relative.isEmpty) {
        continue;
      }
      paths.add(relative);
      final languageId = semanticLanguageIdForPath(relative);
      if (languageId == null) {
        continue;
      }
      if (files.length >= maxIndexedFiles ||
          entry.size > maxIndexedFileBytes ||
          totalBytes + entry.size > maxIndexedTotalBytes) {
        continue;
      }
      try {
        final text = utf8.decode(
          await File(entry.path).readAsBytes(),
          allowMalformed: true,
        );
        if (generation != _generation || _disposed) {
          return;
        }
        files.add(
          indexSourceFile(
            path: relative,
            languageId: languageId,
            text: text,
          ),
        );
        totalBytes += entry.size;
      } catch (error) {
        debugPrint('Gagal mengindeks $relative: $error');
      }
    }

    if (generation != _generation || _disposed) {
      return;
    }
    _index = ProjectIndex.fromFiles(files, paths: paths);
    _ready = true;
    notifyListeners();
  }

  /// Memperbarui indeks satu file setelah editor menyimpannya.
  void updateFromText(String absolutePath, String text) {
    if (_disposed || _rootPath.isEmpty) {
      return;
    }
    final relative = relativePathFor(absolutePath);
    if (relative == null) {
      return;
    }
    final languageId = semanticLanguageIdForPath(relative);
    if (languageId == null) {
      return;
    }
    _index.replaceFile(
      indexSourceFile(
        path: relative,
        languageId: languageId,
        text: text,
      ),
    );
    notifyListeners();
  }

  /// Membuang file dari indeks (mis. setelah dihapus).
  void removePath(String absolutePath) {
    if (_disposed || _rootPath.isEmpty) {
      return;
    }
    final relative = relativePathFor(absolutePath);
    if (relative == null) {
      return;
    }
    _index.removeFile(relative);
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    workspace.removeListener(_onWorkspaceChanged);
    super.dispose();
  }
}
