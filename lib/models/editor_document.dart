import 'package:flutter/foundation.dart';
import 'package:flutter_code_editor/flutter_code_editor.dart';
import 'package:highlight/highlight_core.dart';

import '../autocomplete/models.dart';
import '../core/remote_file.dart';

/// Satu file yang sedang dibuka di editor.
class EditorDocument extends ChangeNotifier {
  EditorDocument({
    required this.path,
    required this.title,
    required this.languageId,
    required this.spec,
    required String text,
    this.mode,
    this.plainMode = false,
    this.remote,
    this.scrollOffset = 0,
  }) : controller = CodeController(
          text: text,
          language: plainMode ? null : mode,
        );

  String path;
  String title;
  final String languageId;
  final LanguageSpec spec;
  final Mode? mode;

  /// Kalau diisi, dokumen ini adalah cermin file di server SSH dan setiap
  /// penyimpanan akan diunggah kembali lewat SFTP.
  final RemoteFileRef? remote;

  /// Mode ringan untuk file besar: tanpa syntax highlight dan fitur editor
  /// yang mahal (autocomplete/outline).
  final bool plainMode;
  final CodeController controller;

  /// Posisi scroll vertikal terakhir, dipulihkan saat tab dibuka kembali.
  double scrollOffset;

  bool _dirty = false;
  bool _disposed = false;

  bool get isDirty => _dirty;

  bool get isDisposed => _disposed;

  /// Dipakai saat file/folder di workspace diganti nama.
  void renameTo(String newPath, String newTitle) {
    path = newPath;
    title = newTitle;
    notifyListeners();
  }

  void markDirty() {
    if (_dirty) {
      return;
    }
    _dirty = true;
    notifyListeners();
  }

  void markSaved() {
    if (!_dirty) {
      return;
    }
    _dirty = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    controller.dispose();
    super.dispose();
  }
}
