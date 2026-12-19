import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../core/binary_inspect.dart';
import '../core/file_utils.dart';
import '../core/i18n.dart';
import '../core/language_registry.dart';
import '../core/large_file.dart';
import '../core/remote_file.dart';
import '../screens/binary_viewer_screen.dart';
import '../screens/editor_screen.dart';
import '../screens/image_viewer_screen.dart';
import '../screens/large_file_viewer_screen.dart';
import 'editor_session.dart';
import 'recent_files_service.dart';
import 'remote_edit_service.dart';
import 'workspace_service.dart';

/// Membuka file dari pohon proyek, quick open, atau hasil pencarian dengan
/// perlindungan ukuran:
///
/// - gambar     -> penampil gambar (zoom, SVG lewat WebView),
/// - biner      -> penampil heksadesimal per halaman (hanya baca),
/// - file kecil -> editor normal (highlight, autocomplete, outline),
/// - file berat -> editor mode ringan (tanpa highlight & autocomplete),
/// - `>= 5 MB`  -> penampil file besar (hanya baca, per halaman).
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
    bool forceText = false,
    bool replaceRoute = false,
  }) async {
    if (!forceText) {
      if (isImageViewerPath(path)) {
        await _openLocalViewer(context, path, image: true);
        return;
      }
      if (isBinaryViewerPath(path)) {
        await _openLocalViewer(context, path, image: false);
        return;
      }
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

    // Ekstensi tidak dikenal tetapi isinya biner/gambar tetap diarahkan ke
    // penampil yang tepat setelah membaca beberapa byte pertama.
    if (!forceText && size > 0) {
      try {
        final raf = await file.open();
        try {
          final sampleLength = size < 8000 ? size : 8000;
          final header = await raf.read(sampleLength);
          final detected = detectBinaryFormat(header, path: path);
          if (looksBinaryBytes(header) || detected != null) {
            if (!context.mounted) {
              return;
            }
            if (detected?.isImage ?? false) {
              await _openLocalViewer(context, path, image: true);
            } else {
              await _openLocalViewer(context, path, image: false);
            }
            return;
          }
        } finally {
          await raf.close();
        }
      } catch (_) {
        // Kegagalan membaca header akan dilaporkan oleh pembacaan utama.
      }
    }

    if (size >= FileSizeLimits.viewerBytes) {
      unawaited(context.read<RecentFilesService>().record(path));
      final route = MaterialPageRoute<void>(
        builder: (_) => LargeFileViewerScreen(path: path),
      );
      if (replaceRoute) {
        await Navigator.of(context).pushReplacement(route);
      } else {
        await Navigator.of(context).push(route);
      }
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
      final route = MaterialPageRoute<void>(
        builder: (_) => LargeFileViewerScreen(path: path),
      );
      if (replaceRoute) {
        await Navigator.of(context).pushReplacement(route);
      } else {
        await Navigator.of(context).push(route);
      }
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

    final route = MaterialPageRoute<void>(builder: (_) => const EditorScreen());
    if (replaceRoute) {
      await Navigator.of(context).pushReplacement(route);
    } else {
      await Navigator.of(context).push(route);
    }
    if (context.mounted) {
      await context.read<WorkspaceService>().refresh();
    }
  }

  static Future<void> _openLocalViewer(
    BuildContext context,
    String path, {
    required bool image,
  }) async {
    if (!context.mounted) {
      return;
    }
    unawaited(context.read<RecentFilesService>().record(path));
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => image
            ? ImageViewerScreen(path: path)
            : BinaryViewerScreen(path: path),
      ),
    );
  }

  /// Membuka isi file SFTP di editor atau penampil gambar/biner. Untuk file
  /// teks, salinan lokalnya disimpan di folder cache aplikasi dan penyimpanan
  /// berikutnya diunggah balik ke server. File gambar/biner hanya disalin
  /// sementara ke cache dan tidak bisa diedit dari penampil.
  static Future<void> openRemoteFile(
    BuildContext context, {
    required RemoteFileRef ref,
    required Uint8List bytes,
    bool pushEditor = false,
  }) async {
    final headerLength =
        bytes.length < kBinaryHeaderBytes ? bytes.length : kBinaryHeaderBytes;
    final header = bytes.length > headerLength
        ? Uint8List.sublistView(bytes, 0, headerLength)
        : Uint8List.fromList(bytes);
    final detected = detectBinaryFormat(header, path: ref.remotePath);
    final imageViewer = !isSvgPath(ref.remotePath) &&
        (isRasterImagePath(ref.remotePath) || (detected?.isImage ?? false));
    final binaryViewer = !imageViewer &&
        (isBinaryFile(ref.remotePath) ||
            looksBinaryBytes(bytes) ||
            detected != null);

    if (imageViewer || binaryViewer) {
      if (bytes.length > RemoteEditService.maxViewerBytes) {
        _snack(
          context,
          context.tr(
            'File terlalu besar untuk dilihat langsung (maksimal 32 MB).',
          ),
        );
        return;
      }
      String path;
      try {
        path = await _writeRemoteViewCopy(ref, bytes);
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
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => imageViewer
              ? ImageViewerScreen(
                  path: path,
                  remotePreview: true,
                  sourceLabel: ref.remotePath,
                )
              : BinaryViewerScreen(
                  path: path,
                  remotePreview: true,
                  sourceLabel: ref.remotePath,
                ),
        ),
      );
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

  static Future<String> _writeRemoteViewCopy(
    RemoteFileRef ref,
    Uint8List bytes,
  ) async {
    final temp = await getTemporaryDirectory();
    final profileKey =
        ref.profileId.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final digest = sha1
        .convert(utf8.encode('${ref.profileId}\n${ref.remotePath}'))
        .toString()
        .substring(0, 12);
    final rawName = baseNameOf(ref.remotePath);
    var safeName = rawName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    if (safeName.isEmpty || safeName == '.' || safeName == '..') {
      safeName = 'file.bin';
    }
    final directory = Directory(
      '${temp.path}/ncode_remote_view/$profileKey/$digest',
    );
    await directory.create(recursive: true);
    final file = File('${directory.path}/$safeName');
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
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
