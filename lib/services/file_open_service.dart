import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/i18n.dart';
import '../core/large_file.dart';
import '../core/language_registry.dart';
import '../core/remote_file.dart';
import '../screens/editor_screen.dart';
import '../screens/large_file_viewer_screen.dart';
import 'editor_session.dart';
import 'recent_files_service.dart';
import 'remote_edit_service.dart';
import 'workspace_service.dart';

/// Membuka file dari pohon proyek, quick open, atau hasil pencarian dengan
/// perlindungan ukuran:
///
/// - file kecil  -> editor normal (highlight, autocomplete, outline),
/// - file berat  -> editor mode ringan (tanpa highlight & autocomplete),
/// - `>= 5 MB`   -> penampil file besar (hanya baca, per halaman).
///
/// "Berat" tidak hanya soal ukuran: file kode beberapa ribu baris atau file
/// dengan satu baris sangat panjang juga dianggap berat supaya tidak membeku.
class FileOpenService {
  const FileOpenService._();

  static Future<void> openEditor(
    BuildContext context,
    String path, {
    bool pushEditor = false,
    int? selectionOffset,
  }) async {
    if (isBinaryFile(path)) {
      _snack(context, context.tr('File biner tidak bisa dibuka'));
      return;
    }

    final file = File(path);
    int size;
    try {
      size = await file.length();
    } catch (error) {
      _snack(
        context,
        context.tr('Gagal membuka file: {error}', {'error': error}),
      );
      return;
    }

    if (!context.mounted) {
      return;
    }

    if (size >= FileSizeLimits.viewerBytes) {
      unawaited(context.read<RecentFilesService>().record(path));
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => LargeFileViewerScreen(path: path),
        ),
      );
      return;
    }

    String text;
    try {
      // allowMalformed: file teks dengan encoding campuran tetap bisa dibuka
      // dan tidak membuat aplikasi gagal.
      text = utf8.decode(
        await file.readAsBytes(),
        allowMalformed: true,
      );
    } catch (error) {
      _snack(
        context,
        context.tr('Gagal membuka file: {error}', {'error': error}),
      );
      return;
    }

    if (!context.mounted) {
      return;
    }

    // File minify (satu baris sangat panjang) tetap berat di editor walau
    // ukurannya belum mencapai batas penampil. Arahkan ke penampil halaman.
    final hasHugeLine = hasLineLongerThan(text, 50000) ||
        (size >= 128 * 1024 && hasLineLongerThan(text, 5000));
    if (hasHugeLine) {
      _snack(
        context,
        context.tr(
          'File berisi baris sangat panjang — dibuka di penampil halaman',
        ),
      );
      unawaited(context.read<RecentFilesService>().record(path));
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => LargeFileViewerScreen(path: path),
        ),
      );
      return;
    }

    final language = languageForPath(path);
    final plainMode = shouldUseLightEditor(
      size: size,
      text: text,
      languageId: language.id,
    );
    final doc = context.read<EditorSession>().open(
          path: path,
          text: text,
          language: language,
          plainMode: plainMode,
        );
    unawaited(context.read<RecentFilesService>().record(path));

    if (selectionOffset != null) {
      doc.controller.selection = TextSelection.collapsed(
        offset: selectionOffset.clamp(0, text.length),
      );
    }

    if (plainMode) {
      _snack(
        context,
        context.tr(
          'Mode ringan: {size} — highlight dan autocomplete dimatikan '
          'supaya tetap lancar',
          {'size': formatByteSize(size)},
        ),
      );
    }

    if (!pushEditor || !context.mounted) {
      return;
    }

    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const EditorScreen()),
    );
    if (context.mounted) {
      await context.read<WorkspaceService>().refresh();
    }
  }

  /// Membuka isi file SFTP di editor. Salinan lokalnya disimpan di folder
  /// cache aplikasi; penyimpanan berikutnya akan diunggah balik ke server.
  static Future<void> openRemoteFile(
    BuildContext context, {
    required RemoteFileRef ref,
    required Uint8List bytes,
    bool pushEditor = false,
  }) async {
    if (isBinaryFile(ref.remotePath) || _looksBinary(bytes)) {
      _snack(context, context.tr('File biner tidak bisa dibuka'));
      return;
    }
    if (bytes.length > RemoteEditService.maxEditBytes) {
      _snack(
        context,
        context.tr(
          'File terlalu besar untuk diedit langsung (maksimal 2 MB).',
        ),
      );
      return;
    }

    String path;
    try {
      path = await context.read<RemoteEditService>().writeMirror(ref, bytes);
    } catch (error) {
      _snack(
        context,
        context.tr('Gagal membuka file: {error}', {'error': error}),
      );
      return;
    }

    final text = utf8.decode(bytes, allowMalformed: true);
    if (hasLineLongerThan(text, 50000)) {
      _snack(
        context,
        context.tr(
          'File berisi baris sangat panjang — tidak bisa diedit langsung',
        ),
      );
      return;
    }

    if (!context.mounted) {
      return;
    }
    final language = languageForPath(ref.remotePath);
    final plainMode = shouldUseLightEditor(
      size: bytes.length,
      text: text,
      languageId: language.id,
    );
    context.read<EditorSession>().open(
          path: path,
          text: text,
          language: language,
          plainMode: plainMode,
          remoteFile: ref,
        );
    if (plainMode) {
      _snack(
        context,
        context.tr(
          'Mode ringan: {size} — highlight dan autocomplete dimatikan '
          'supaya tetap lancar',
          {'size': formatByteSize(bytes.length)},
        ),
      );
    }

    if (!pushEditor || !context.mounted) {
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const EditorScreen()),
    );
  }

  static bool _looksBinary(Uint8List bytes) {
    final limit = bytes.length < 8000 ? bytes.length : 8000;
    for (var index = 0; index < limit; index++) {
      if (bytes[index] == 0) {
        return true;
      }
    }
    return false;
  }

  static void _snack(BuildContext context, String message) {
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }
}
