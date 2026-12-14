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
}
