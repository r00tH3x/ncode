import 'dart:io';

import 'package:flutter/services.dart';

/// Hasil pemilihan folder lewat Storage Access Framework.
class SafFolderResult {
  const SafFolderResult({required this.name, required this.fileCount});

  /// Nama folder yang dipilih (dari dokumen root SAF).
  final String name;
  final int fileCount;
}

/// Jembatan ke `SafImportBridge.kt` di Android.
///
/// Dipakai karena Android 11+ memblokir pembacaan folder bersama lewat path
/// biasa; SAF menyalin isi folder ke penyimpanan aplikasi.
class SafImportService {
  const SafImportService._();

  static const MethodChannel _channel = MethodChannel('com.nusacode.ncode/saf');

  static bool get isSupported => Platform.isAndroid;

  /// Membuka pemilih folder lalu menyalin isinya ke [targetPath].
  ///
  /// Mengembalikan `null` kalau pengguna membatalkan pemilihan.
  static Future<SafFolderResult?> pickAndImportFolder(
    String targetPath,
  ) async {
    final result = await _channel.invokeMapMethod<String, Object?>(
        'pickAndImportFolder', <String, Object?>{
      'targetPath': targetPath,
    });
    if (result == null) {
      return null;
    }
    return SafFolderResult(
      name: (result['name'] as String?) ?? '',
      fileCount: (result['fileCount'] as num?)?.toInt() ?? 0,
    );
  }

  /// Membuka pemilih folder SAF untuk akses langsung (baca/tulis) ke folder
  /// eksternal. Izin persisten disimpan di Android.
  static Future<SafPickedFolder?> pickFolder() async {
    final result = await _channel.invokeMapMethod<String, Object?>(
      'pickFolder',
    );
    if (result == null) {
      return null;
    }
    final uri = '${result['uri'] ?? ''}';
    if (uri.isEmpty) {
      return null;
    }
    return SafPickedFolder(
      uri: uri,
      name: '${result['name'] ?? ''}',
    );
  }

  static Future<SafTreeListing> listFolder(
    String uri, {
    int maxEntries = 1500,
  }) async {
    final result = await _channel.invokeMapMethod<String, Object?>(
      'listFolder',
      <String, Object?>{
        'uri': uri,
        'maxEntries': maxEntries,
      },
    );
    final rootDocId = '${result?['rootDocId'] ?? ''}';
    final rawEntries = result?['entries'];
    final entries = <SafTreeEntry>[];
    if (rawEntries is List) {
      for (final item in rawEntries) {
        if (item is! Map) {
          continue;
        }
        final map = Map<String, Object?>.from(item);
        final path = '${map['path'] ?? ''}';
        final docId = '${map['docId'] ?? ''}';
        final name = '${map['name'] ?? ''}';
        if (path.isEmpty || docId.isEmpty || name.isEmpty) {
          continue;
        }
        entries.add(
          SafTreeEntry(
            path: path,
            docId: docId,
            name: name,
            isDir: map['isDir'] == true,
            size: (map['size'] as num?)?.toInt() ?? 0,
            mime: map['mime'] as String?,
          ),
        );
      }
    }
    return SafTreeListing(
      rootDocId: rootDocId,
      entries: entries,
      truncated: result?['truncated'] == true,
    );
  }

  static Future<Uint8List> readFile(
    String uri,
    String docId, {
    int maxBytes = 16 * 1024 * 1024,
  }) async {
    final bytes = await _channel.invokeMethod<Uint8List>(
      'readFile',
      <String, Object?>{
        'uri': uri,
        'docId': docId,
        'maxBytes': maxBytes,
      },
    );
    return bytes ?? Uint8List(0);
  }

  static Future<String?> writeFileByPath(
    String uri,
    String relativePath,
    Uint8List bytes,
  ) async {
    final result = await _channel.invokeMapMethod<String, Object?>(
      'writeFileByPath',
      <String, Object?>{
        'uri': uri,
        'path': relativePath,
        'bytes': bytes,
      },
    );
    return '${result?['docId'] ?? ''}';
  }

  static Future<String?> createFile(
    String uri,
    String parentDocId,
    String name,
    String mime,
  ) async {
    final result = await _channel.invokeMapMethod<String, Object?>(
      'createFile',
      <String, Object?>{
        'uri': uri,
        'parentDocId': parentDocId,
        'name': name,
        'mime': mime,
      },
    );
    return '${result?['docId'] ?? ''}';
  }

  static Future<bool> deleteDocument(String uri, String docId) async {
    final result = await _channel.invokeMethod<bool>(
      'deleteDocument',
      <String, Object?>{
        'uri': uri,
        'docId': docId,
      },
    );
    return result ?? false;
  }

  static Future<void> releasePermission(String uri) async {
    await _channel.invokeMethod<void>(
      'releasePermission',
      <String, Object?>{'uri': uri},
    );
  }
}

/// Folder eksternal yang dipilih lewat SAF (URI tree + nama tampilan).
class SafPickedFolder {
  const SafPickedFolder({required this.uri, required this.name});

  final String uri;
  final String name;
}

/// Satu file/folder di dalam pohon folder eksternal SAF.
class SafTreeEntry {
  const SafTreeEntry({
    required this.path,
    required this.docId,
    required this.name,
    required this.isDir,
    required this.size,
    this.mime,
  });

  /// Path relatif terhadap akar folder, mis. `src/main.dart`.
  final String path;
  final String docId;
  final String name;
  final bool isDir;
  final int size;
  final String? mime;
}

/// Hasil pemindaian pohon folder SAF.
class SafTreeListing {
  const SafTreeListing({
    required this.rootDocId,
    required this.entries,
    required this.truncated,
  });

  final String rootDocId;
  final List<SafTreeEntry> entries;
  final bool truncated;
}
