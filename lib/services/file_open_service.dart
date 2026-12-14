import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/large_file.dart';
import '../core/language_registry.dart';
import '../screens/editor_screen.dart';
import '../screens/large_file_viewer_screen.dart';
import 'editor_session.dart';
import 'workspace_service.dart';

/// Membuka file dari pohon proyek, quick open, atau hasil pencarian dengan
/// perlindungan ukuran:
///
/// - `< 1 MB`  -> editor normal (highlight, autocomplete, outline),
/// - `1-5 MB`  -> editor mode ringan (tanpa highlight & autocomplete),
/// - `>= 5 MB` -> penampil file besar (hanya baca, per halaman).
class FileOpenService {
  const FileOpenService._();

  static Future<void> openEditor(
    BuildContext context,
    String path, {
    bool pushEditor = false,
    int? selectionOffset,
  }) async {
    if (isBinaryFile(path)) {
      _snack(context, 'File biner tidak bisa dibuka');
      return;
    }

    final file = File(path);
    int size;
    try {
      size = await file.length();
    } catch (error) {
      _snack(context, 'Gagal membuka file: $error');
      return;
    }

    if (!context.mounted) {
      return;
    }

    if (size >= FileSizeLimits.viewerBytes) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => LargeFileViewerScreen(path: path),
        ),
      );
      return;
    }

    String text;
    try {
      text = await file.readAsString();
    } catch (error) {
      _snack(context, 'Gagal membuka file: $error');
      return;
    }

    if (!context.mounted) {
      return;
    }

    final plainMode = size >= FileSizeLimits.lightEditorBytes;
    final doc = context.read<EditorSession>().open(
          path: path,
          text: text,
          language: languageForPath(path),
          plainMode: plainMode,
        );

    if (selectionOffset != null) {
      doc.controller.selection = TextSelection.collapsed(
        offset: selectionOffset.clamp(0, text.length),
      );
    }

    if (plainMode) {
      _snack(
        context,
        'Mode ringan: ${formatByteSize(size)} — highlight dan autocomplete '
        'dimatikan supaya tetap lancar',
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
