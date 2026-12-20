import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/saf_folder.dart';
import 'saf_import_service.dart';
import 'workspace_service.dart';

/// Kesalahan folder eksternal dengan pesan yang bisa diterjemahkan UI.
class SafFolderException implements Exception {
  const SafFolderException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Mengelola daftar folder eksternal (SAF) dan cermin lokalnya.
///
/// File eksternal dibaca ke salinan kerja di penyimpanan aplikasi supaya bisa
/// dibuka editor yang ada; saat disimpan, isinya ditulis balik ke folder asli
/// lewat content URI SAF. Izin persisten dipegang Android, bukan izin storage
/// luas.
class SafFolderService extends ChangeNotifier {
  static const String _prefsKey = 'saf_folders_v1';
  static const int maxFileBytes = 16 * 1024 * 1024;

  SharedPreferences? _prefs;
  String _mirrorRoot = '';
  List<SafFolderInfo> _folders = const <SafFolderInfo>[];
  String? _lastError;
  bool _initialized = false;

  bool get isSupported => SafImportService.isSupported;

  bool get isInitialized => _initialized;

  List<SafFolderInfo> get folders => List<SafFolderInfo>.unmodifiable(_folders);

  String? get lastError => _lastError;

  String get mirrorRoot => _mirrorRoot;

  Future<void> initialize() async {
    _prefs = await SharedPreferences.getInstance();
    _folders = decodeSafFolders(_prefs?.getString(_prefsKey));
    try {
      final support = await getApplicationSupportDirectory();
      _mirrorRoot = '${support.path}/saf_mirror';
      await Directory(_mirrorRoot).create(recursive: true);
    } catch (error) {
      debugPrint('Gagal menyiapkan salinan folder eksternal: $error');
    }
    _initialized = true;
  }

  /// Membuka pemilih folder SAF dan menyimpan folder yang dipilih.
  ///
  /// Mengembalikan `null` kalau pengguna membatalkan dialog.
  Future<SafFolderInfo?> addFolder() async {
    final picked = await SafImportService.pickFolder();
    if (picked == null) {
      return null;
    }
    for (final existing in _folders) {
      if (existing.uri == picked.uri) {
        return existing;
      }
    }
    final name =
        picked.name.trim().isEmpty ? 'Folder eksternal' : picked.name.trim();
    var id = 'saf-${DateTime.now().microsecondsSinceEpoch}';
    var suffix = 1;
    while (_folders.any((folder) => folder.id == id)) {
      id = 'saf-${DateTime.now().microsecondsSinceEpoch}-${suffix++}';
    }
    final folder = SafFolderInfo(id: id, name: name, uri: picked.uri);
    _folders = <SafFolderInfo>[..._folders, folder];
    await _persist();
    notifyListeners();
    return folder;
  }

  /// Menghapus folder dari daftar dan melepas izin persisten SAF.
  ///
  /// File di folder asli tidak disentuh.
  Future<void> removeFolder(String id) async {
    final index = _folders.indexWhere((folder) => folder.id == id);
    if (index < 0) {
      return;
    }
    final removed = _folders[index];
    _folders = <SafFolderInfo>[
      for (final folder in _folders)
        if (folder.id != id) folder,
    ];
    await _persist();
    try {
      await SafImportService.releasePermission(removed.uri);
    } catch (_) {
      // Izin mungkin sudah dicabut sistem atau hanya sementara.
    }
    if (_mirrorRoot.isNotEmpty && isValidSafFolderId(id)) {
      try {
        final directory = Directory('$_mirrorRoot/$id');
        if (await directory.exists()) {
          await directory.delete(recursive: true);
        }
      } catch (error) {
        debugPrint('Gagal membersihkan salinan folder eksternal: $error');
      }
    }
    notifyListeners();
  }

  void clearError() {
    if (_lastError == null) {
      return;
    }
    _lastError = null;
    notifyListeners();
  }

  Future<SafTreeListing> listFolder(SafFolderInfo folder) {
    return SafImportService.listFolder(folder.uri);
  }

  /// Path lokal cermin untuk file [relativePath] di [folder].
  String mirrorPathFor(SafFolderInfo folder, String relativePath) {
    final path = safMirrorPath(_mirrorRoot, folder.id, relativePath);
    if (path == null) {
      throw const SafFolderException('Path file eksternal tidak valid.');
    }
    return path;
  }

  bool ownsMirrorPath(String absolutePath) {
    final relative = _mirrorRelativePathOf(absolutePath);
    return relative != null;
  }

  /// Menyalin file SAF ke cermin lokal lalu mengembalikan path lokalnya.
  Future<String> fetchFileToMirror(
    SafFolderInfo folder,
    SafTreeEntry entry,
  ) async {
    if (entry.isDir) {
      throw const SafFolderException('Item bukan file.');
    }
    if (entry.size > maxFileBytes) {
      throw const SafFolderException(
        'File terlalu besar untuk dibuka dari folder eksternal (maks. 16 MB).',
      );
    }
    Uint8List bytes;
    try {
      bytes = await SafImportService.readFile(
        folder.uri,
        entry.docId,
        maxBytes: maxFileBytes,
      );
    } on PlatformException catch (error) {
      if (error.code == 'too_large') {
        throw const SafFolderException(
          'File terlalu besar untuk dibuka dari folder eksternal '
          '(maks. 16 MB).',
        );
      }
      rethrow;
    }
    final localPath = mirrorPathFor(folder, entry.path);
    final file = File(localPath);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes, flush: true);
    return localPath;
  }

  /// Menulis isi file yang baru disimpan editor balik ke folder SAF.
  ///
  /// Tidak melakukan apa pun kalau [localPath] bukan file cermin SAF.
  Future<void> syncSavedFile(String localPath, String text) async {
    final relative = _mirrorRelativePathOf(localPath);
    if (relative == null) {
      return;
    }
    final segments = relative.split('/');
    final folderId = segments.first;
    final relativePath = segments.sublist(1).join('/');
    SafFolderInfo? folder;
    for (final candidate in _folders) {
      if (candidate.id == folderId) {
        folder = candidate;
        break;
      }
    }
    if (folder == null) {
      return;
    }
    try {
      await SafImportService.writeFileByPath(
        folder.uri,
        relativePath,
        Uint8List.fromList(utf8.encode(text)),
      );
      if (_lastError != null) {
        _lastError = null;
        notifyListeners();
      }
    } catch (error) {
      _lastError = '$error';
      notifyListeners();
      rethrow;
    }
  }

  /// Menyalin file eksternal ke akar proyek internal yang sedang aktif.
  Future<String> importToWorkspace(
    WorkspaceService workspace,
    SafFolderInfo folder,
    SafTreeEntry entry,
  ) async {
    if (entry.isDir) {
      throw const SafFolderException('Item bukan file.');
    }
    final root = workspace.rootPath;
    if (root.isEmpty) {
      throw const SafFolderException('Workspace belum siap');
    }
    if (entry.size > maxFileBytes) {
      throw const SafFolderException(
        'File terlalu besar untuk dibuka dari folder eksternal (maks. 16 MB).',
      );
    }
    final bytes = await SafImportService.readFile(
      folder.uri,
      entry.docId,
      maxBytes: maxFileBytes,
    );
    final target = await _uniqueWorkspaceTarget(root, entry.name);
    await File(target).writeAsBytes(bytes, flush: true);
    await workspace.refresh();
    return target;
  }

  Future<void> createFile(
    SafFolderInfo folder,
    String parentDocId,
    String name,
  ) async {
    final trimmed = name.trim();
    if (!isValidSafEntryName(trimmed)) {
      throw const SafFolderException('Nama file tidak valid.');
    }
    await SafImportService.createFile(
      folder.uri,
      parentDocId,
      trimmed,
      safMimeForName(trimmed),
    );
  }

  Future<void> deleteEntry(SafFolderInfo folder, SafTreeEntry entry) async {
    await SafImportService.deleteDocument(folder.uri, entry.docId);
    if (_mirrorRoot.isEmpty) {
      return;
    }
    final localPath = safMirrorPath(_mirrorRoot, folder.id, entry.path);
    if (localPath == null) {
      return;
    }
    try {
      final file = File(localPath);
      if (await file.exists()) {
        await file.delete();
      }
      final directory = Directory(localPath);
      if (await directory.exists()) {
        await directory.delete(recursive: true);
      }
    } catch (_) {
      // Salinan kerja boleh tetap ada; item asli sudah dihapus.
    }
  }

  String? _mirrorRelativePathOf(String absolutePath) {
    final relative = safMirrorRelativePath(_mirrorRoot, absolutePath);
    if (relative == null) {
      return null;
    }
    final segments = relative.split('/');
    if (segments.length < 2) {
      return null;
    }
    final folderId = segments.first;
    if (!_folders.any((folder) => folder.id == folderId)) {
      return null;
    }
    return relative;
  }

  Future<String> _uniqueWorkspaceTarget(String root, String name) async {
    final base = name.replaceAll(RegExp(r'[/\\]'), '').trim();
    final safe = base.isEmpty || base == '.' || base == '..' ? 'file' : base;
    var candidate = safe;
    var counter = 1;
    while (await File('$root/$candidate').exists() ||
        await Directory('$root/$candidate').exists()) {
      final dot = safe.lastIndexOf('.');
      candidate = dot > 0
          ? '${safe.substring(0, dot)}($counter)${safe.substring(dot)}'
          : '$safe($counter)';
      counter++;
    }
    return '$root/$candidate';
  }

  Future<void> _persist() async {
    await _prefs?.setString(_prefsKey, encodeSafFolders(_folders));
  }
}
