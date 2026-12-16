import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/i18n.dart';
import '../core/large_file.dart';
import '../core/language_registry.dart';
import '../screens/editor_screen.dart';
import '../screens/large_file_viewer_screen.dart';
import 'editor_session.dart';
import 'recent_files_service.dart';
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

  static void _snack(BuildContext context, String message) {
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }
}
