import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../core/file_utils.dart';
import '../core/i18n.dart';
import 'saf_import_service.dart';
import 'workspace_service.dart';

class ImportSummary {
  const ImportSummary({required this.folderName, required this.fileCount});

  final String folderName;
  final int fileCount;
}

/// Impor/ekspor proyek: folder dari penyimpanan, ZIP, dan ekspor ZIP.
class ProjectIoService {
  const ProjectIoService._();

  static const Set<String> _ignoredNames = <String>{
    '.git',
    '.dart_tool',
    '.idea',
    '.vscode',
    '.gradle',
    'node_modules',
    'build',
  };

  /// Impor folder proyek.
  ///
  /// Di Android memakai SAF (Storage Access Framework) supaya isi folder
  /// benar-benar ikut tersalin di Android 11+, lalu jatuh ke cara path biasa
  /// kalau jembatan SAF tidak tersedia.
  static String _t(String key, [Map<String, Object?>? args]) {
    return AppStrings.current.translate(key, args);
  }

  static Future<ImportSummary?> importFolder(WorkspaceService workspace) async {
    final root = workspace.rootDirectory;
    if (root == null) {
      throw StateError(_t('Workspace belum siap'));
    }

    if (!SafImportService.isSupported) {
      return _importFolderByPath(workspace);
    }

    final stamp = DateTime.now().microsecondsSinceEpoch;
    final staging = Directory('${root.path}/.impor-$stamp');
    await staging.create(recursive: true);

    SafFolderResult? picked;
    try {
      picked = await SafImportService.pickAndImportFolder(staging.path);
    } on MissingPluginException {
      await _deleteQuietly(staging);
      return _importFolderByPath(workspace);
    } catch (error) {
      await _deleteQuietly(staging);
      throw FileSystemException(
        _t('Folder gagal diimpor: {error}', {'error': error}),
      );
    }

    if (picked == null) {
      await _deleteQuietly(staging);
      return null;
    }

    final requested = _sanitizeName(picked.name);
    final folderName = await _uniqueName(
      root.path,
      requested.isEmpty ? 'proyek-impor' : requested,
    );
    final target = Directory('${root.path}/$folderName');

    var folderNameFinal = folderName;
    try {
      await staging.rename(target.path);
    } on FileSystemException {
      // Kalau gagal diganti nama, salin isinya ke nama yang rapi. Kalau itu
      // juga gagal, tetap pakai folder staging agar file tidak hilang.
      try {
        await _copyDirectory(staging, target);
        await _deleteQuietly(staging);
      } catch (_) {
        folderNameFinal = baseNameOf(staging.path);
      }
    }

    await workspace.refresh();
    return ImportSummary(
      folderName: folderNameFinal,
      fileCount: picked.fileCount,
    );
  }

  static Future<void> _deleteQuietly(Directory directory) async {
    try {
      if (await directory.exists()) {
        await directory.delete(recursive: true);
      }
    } catch (_) {
      // Abaikan: folder sementara bisa dibersihkan nanti.
    }
  }

  /// Jalur lama: menyalin folder memakai path biasa (desktop atau Android
  /// yang masih mengizinkan akses langsung).
  static Future<ImportSummary?> _importFolderByPath(
    WorkspaceService workspace,
  ) async {
    final selected = await FilePicker.platform.getDirectoryPath(
      dialogTitle: _t('Pilih folder proyek'),
    );
    if (selected == null) {
      return null;
    }

    final source = Directory(selected);
    if (!await source.exists()) {
      throw FileSystemException(_t('Folder tidak bisa dibaca'));
    }

    final root = workspace.rootDirectory;
    if (root == null) {
      throw StateError(_t('Workspace belum siap'));
    }

    final baseName = baseNameOf(selected);
    final folderName = await _uniqueName(
      root.path,
      baseName.isEmpty ? 'proyek-impor' : baseName,
    );
    final target = Directory('${root.path}/$folderName');

    int count;
    try {
      count = await _copyDirectory(source, target);
    } on FileSystemException {
      throw FileSystemException(
        _t(
          'Folder tidak bisa dibaca. Android membatasi akses folder dari '
          'penyimpanan bersama; coba Impor ZIP atau salin foldernya ke '
          'penyimpanan aplikasi.',
        ),
        selected,
      );
    }

    await workspace.refresh();
    return ImportSummary(folderName: folderName, fileCount: count);
  }

  /// Mengimpor beberapa file sekaligus ke satu folder baru.
  ///
  /// File dari pemilih Android disalin ke cache aplikasi, jadi cara ini tetap
  /// bekerja di Android versi baru walaupun folder bersama dibatasi.
  static Future<ImportSummary?> importFiles(WorkspaceService workspace) async {
    final result = await FilePicker.platform.pickFiles(
      dialogTitle: _t('Pilih file untuk diimpor'),
      allowMultiple: true,
    );
    if (result == null || result.files.isEmpty) {
      return null;
    }

    final root = workspace.rootDirectory;
    if (root == null) {
      throw StateError(_t('Workspace belum siap'));
    }

    final folderName = await _uniqueName(root.path, 'impor-file');
    final target = Directory('${root.path}/$folderName');
    await target.create(recursive: true);

    var count = 0;
    for (final picked in result.files) {
      final name = _sanitizeName(picked.name);
      if (name.isEmpty) {
        continue;
      }
      final destination = await _uniqueFile(target.path, name);
      if (picked.path != null) {
        await File(picked.path!).copy(destination.path);
        count++;
      } else if (picked.bytes != null) {
        await destination.writeAsBytes(picked.bytes!, flush: true);
        count++;
      }
    }

    await workspace.refresh();
    return ImportSummary(folderName: folderName, fileCount: count);
  }

  static Future<ImportSummary?> importZip(WorkspaceService workspace) async {
    final result = await FilePicker.platform.pickFiles(
      dialogTitle: _t('Pilih file ZIP proyek'),
      type: FileType.custom,
      allowedExtensions: <String>['zip'],
    );
    if (result == null || result.files.isEmpty) {
      return null;
    }

    final picked = result.files.single;
    final sourcePath = picked.path;
    if (sourcePath == null) {
      throw FileSystemException(_t('File ZIP tidak bisa dibaca'));
    }

    final root = workspace.rootDirectory;
    if (root == null) {
      throw StateError(_t('Workspace belum siap'));
    }

    var baseName = picked.name;
    if (baseName.toLowerCase().endsWith('.zip')) {
      baseName = baseName.substring(0, baseName.length - 4);
    }
    final folderName = await _uniqueName(
      root.path,
      baseName.isEmpty ? 'proyek-zip' : baseName,
    );
    final target = Directory('${root.path}/$folderName');
    await target.create(recursive: true);

    var count = 0;
    // Baca ZIP langsung dari file, bukan lewat readAsBytes, supaya ZIP besar
    // tidak perlu dimuat seluruhnya ke memori.
    final input = InputFileStream(sourcePath);
    try {
      final archive = ZipDecoder().decodeBuffer(input);
      for (final entry in archive.files) {
        final segments = _safeSegments(entry.name);
        if (segments == null || segments.isEmpty) {
          continue;
        }
        if (segments.any(_ignoredNames.contains)) {
          continue;
        }

        final path = '${target.path}/${segments.join('/')}';
        if (entry.isFile) {
          final file = File(path);
          await file.parent.create(recursive: true);
          try {
            final content = entry.content;
            if (content is List<int>) {
              await file.writeAsBytes(content, flush: true);
              count++;
            }
          } finally {
            // Lepaskan hasil dekompresi per entri agar memori tidak menumpuk.
            entry.clear();
          }
        } else {
          await Directory(path).create(recursive: true);
        }
      }
    } finally {
      input.closeSync();
    }

    await workspace.refresh();
    return ImportSummary(folderName: folderName, fileCount: count);
  }

  static Future<File?> exportZip(WorkspaceService workspace) async {
    final root = workspace.rootDirectory;
    if (root == null) {
      return null;
    }

    final temp = await getTemporaryDirectory();
    final stamp = DateTime.now()
        .toIso8601String()
        .replaceAll(RegExp(r'[:.]'), '-')
        .replaceAll('T', '_');
    final zipFile = File('${temp.path}/ncode-$stamp.zip');

    final encoder = ZipFileEncoder();
    encoder.create(zipFile.path);
    try {
      await _addDirectory(encoder, root, '');
    } finally {
      encoder.closeSync();
    }

    return zipFile;
  }

  static Future<void> shareFile(File file) async {
    await Share.shareXFiles(
      <XFile>[XFile(file.path)],
      text: _t('Proyek dari Ncode'),
    );
  }

  static Future<int> _copyDirectory(Directory source, Directory target) async {
    await target.create(recursive: true);
    var count = 0;

    await for (final entity in source.list(followLinks: false)) {
      final name = baseNameOf(entity.path);
      if (name.isEmpty || _ignoredNames.contains(name)) {
        continue;
      }

      if (entity is Directory) {
        count += await _copyDirectory(
          entity,
          Directory('${target.path}/$name'),
        );
      } else if (entity is File) {
        await entity.copy('${target.path}/$name');
        count++;
      }
    }

    return count;
  }

  static String _sanitizeName(String name) {
    final cleaned = name.replaceAll(RegExp(r'[/\\]'), '').trim();
    return cleaned == '.' || cleaned == '..' ? '' : cleaned;
  }

  static Future<File> _uniqueFile(String dirPath, String name) async {
    var candidate = File('$dirPath/$name');
    var counter = 1;
    final dot = name.lastIndexOf('.');
    final base = dot > 0 ? name.substring(0, dot) : name;
    final ext = dot > 0 ? name.substring(dot) : '';
    while (await candidate.exists()) {
      candidate = File('$dirPath/$base($counter)$ext');
      counter++;
    }
    return candidate;
  }

  static Future<void> _addDirectory(
    ZipFileEncoder encoder,
    Directory directory,
    String relativePath,
  ) async {
    await for (final entity in directory.list(followLinks: false)) {
      final name = baseNameOf(entity.path);
      if (name.isEmpty || _ignoredNames.contains(name)) {
        continue;
      }
      final relative = relativePath.isEmpty ? name : '$relativePath/$name';

      if (entity is Directory) {
        await _addDirectory(encoder, entity, relative);
      } else if (entity is File) {
        await encoder.addFile(entity, relative);
      }
    }
  }

  static List<String>? _safeSegments(String name) {
    final normalized = name.replaceAll('\\', '/');
    if (normalized.startsWith('/') || normalized.contains('\u0000')) {
      return null;
    }
    final segments = <String>[];
    for (final part in normalized.split('/')) {
      if (part.isEmpty || part == '.') {
        continue;
      }
      if (part == '..') {
        return null;
      }
      segments.add(part);
    }
    return segments;
  }

  static Future<String> _uniqueName(String parent, String baseName) async {
    final sanitized = baseName.replaceAll(RegExp(r'[/\\]'), '').trim();
    final base = sanitized.isEmpty ? 'proyek' : sanitized;

    var candidate = base;
    var counter = 1;
    while (await File('$parent/$candidate').exists() ||
        await Directory('$parent/$candidate').exists()) {
      candidate = '$base-$counter';
      counter++;
    }
    return candidate;
  }
}
