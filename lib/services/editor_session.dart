import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../core/file_utils.dart';
import '../core/large_file.dart';
import '../core/language_registry.dart';
import '../core/remote_file.dart';
import '../core/tab_order.dart';
import '../core/workspace_registry.dart';
import '../models/editor_document.dart';
import 'local_history_service.dart';
import 'preview_server.dart';
import 'remote_edit_service.dart';
import 'saf_folder_service.dart';
import 'session_store.dart';
import 'workspace_service.dart';

/// Menyimpan daftar tab yang sedang dibuka dan menangani auto-save.
class EditorSession extends ChangeNotifier {
  EditorSession({
    required this.workspace,
    this.history,
    this.remoteEdit,
    this.safFolders,
    this.onSaved,
    SessionStore? store,
  })  : store = store ?? SessionStore(),
        _workspaceId = workspace.activeId {
    workspace.addListener(_onWorkspaceChanged);
  }

  final WorkspaceService workspace;

  /// Kalau diisi, setiap simpanan juga dicatat sebagai snapshot pemulihan.
  final LocalHistoryService? history;

  /// Kalau diisi, dokumen remote diunggah balik ke server saat disimpan.
  final RemoteEditService? remoteEdit;

  /// Kalau diisi, file dari cermin folder eksternal SAF ditulis balik ke SAF.
  final SafFolderService? safFolders;

  /// Dipanggil setelah teks berhasil disimpan, untuk memperbarui indeks
  /// semantik proyek tanpa memindai ulang seluruh workspace.
  final void Function(String path, String text)? onSaved;

  /// Penyimpanan daftar tab untuk dipulihkan saat aplikasi dibuka lagi.
  final SessionStore store;

  Timer? _persistTimer;
  bool _restored = false;

  /// Proyek yang tab-nya sedang dimuat. Setiap proyek punya daftar tab sendiri.
  String? _workspaceId;

  final List<EditorDocument> _documents = <EditorDocument>[];
  final Map<String, Timer> _saveTimers = <String, Timer>{};
  final Map<String, String> _lastSavedText = <String, String>{};
  int _activeIndex = -1;

  List<EditorDocument> get documents =>
      List<EditorDocument>.unmodifiable(_documents);

  int get activeIndex => _activeIndex;

  bool get isEmpty => _documents.isEmpty;

  EditorDocument? get active {
    if (_activeIndex < 0 || _activeIndex >= _documents.length) {
      return null;
    }
    return _documents[_activeIndex];
  }

  EditorDocument open({
    required String path,
    required String text,
    required LanguageDefinition language,
    bool plainMode = false,
    RemoteFileRef? remoteFile,
    int? cursorOffset,
    double? scrollOffset,
  }) {
    final existing = _documents.indexWhere((doc) => doc.path == path);
    if (existing >= 0) {
      _activeIndex = existing;
      notifyListeners();
      return _documents[existing];
    }

    final doc = EditorDocument(
      path: path,
      title: baseNameOf(path),
      languageId: language.id,
      spec: language.spec,
      text: text,
      mode: language.mode,
      plainMode: plainMode,
      remote: remoteFile,
      scrollOffset:
          scrollOffset != null && scrollOffset.isFinite && scrollOffset >= 0
              ? scrollOffset
              : 0,
    );
    _lastSavedText[path] = text;
    if (cursorOffset != null) {
      final offset = cursorOffset.clamp(0, text.length).toInt();
      doc.controller.selection = TextSelection.collapsed(offset: offset);
    }
    doc.controller.addListener(() => _onDocumentChanged(doc));

    _documents.add(doc);
    _activeIndex = _documents.length - 1;
    notifyListeners();
    _schedulePersist();
    return doc;
  }

  void _onDocumentChanged(EditorDocument doc) {
    final text = doc.controller.fullText;
    if (_lastSavedText[doc.path] == text) {
      return;
    }

    final wasDirty = doc.isDirty;
    doc.markDirty();
    if (!wasDirty) {
      notifyListeners();
    }

    _saveTimers[doc.path]?.cancel();
    _saveTimers[doc.path] = Timer(const Duration(milliseconds: 900), () {
      unawaited(save(doc));
    });
    _schedulePersist();
  }

  /// Menyimpan dokumen ke disk dan (untuk file remote) mengunggahnya ke
  /// server. [forceRemote] menimpa file di server walau terdeteksi berubah.
  Future<void> save(EditorDocument doc, {bool forceRemote = false}) async {
    _saveTimers.remove(doc.path)?.cancel();

    final text = doc.controller.fullText;
    final remote = doc.remote;
    final forced = forceRemote && remote != null;
    if (_lastSavedText[doc.path] == text && !forced) {
      if (doc.isDirty) {
        doc.markSaved();
        notifyListeners();
      }
      return;
    }

    try {
      await workspace.writeText(doc.path, text);
      await safFolders?.syncSavedFile(doc.path, text);
      _lastSavedText[doc.path] = text;
      final wasDirty = doc.isDirty;
      doc.markSaved();
      if (wasDirty) {
        notifyListeners();
      }
      onSaved?.call(doc.path, text);
      if (remote == null) {
        PreviewServer.instance.notifyFileChanged();
        if (!doc.plainMode) {
          await history?.record(doc.path, text);
        }
      } else {
        final uploaded = await remoteEdit?.saveFile(
          remote,
          text,
          force: forceRemote,
        );
        if (uploaded == false) {
          debugPrint('Gagal mengunggah ${remote.remotePath} ke server');
        }
      }
    } catch (error) {
      debugPrint('Gagal menyimpan ${doc.path}: $error');
    }
  }

  /// Memuat ulang isi dokumen dari disk setelah file diubah di luar editor
  /// (mis. oleh "Ganti di proyek").
  ///
  /// Perubahan yang belum tersimpan sebaiknya disimpan dulu lewat [saveAll].
  Future<void> reloadFromDisk(String path) async {
    final index = _documents.indexWhere((doc) => doc.path == path);
    if (index < 0) {
      return;
    }
    final doc = _documents[index];
    _saveTimers.remove(path)?.cancel();
    try {
      final text = await File(path).readAsString();
      final offset =
          doc.controller.selection.start.clamp(0, text.length).toInt();
      _lastSavedText[path] = text;
      doc.controller.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: offset),
      );
      final wasDirty = doc.isDirty;
      doc.markSaved();
      onSaved?.call(path, text);
      if (wasDirty) {
        notifyListeners();
      }
    } catch (error) {
      debugPrint('Gagal memuat ulang $path: $error');
    }
  }

  Future<void> saveActive() async {
    final doc = active;
    if (doc != null) {
      await save(doc);
    }
  }

  Future<void> saveAll() async {
    for (final doc in List<EditorDocument>.of(_documents)) {
      await save(doc);
    }
  }

  Future<void> setActive(int index) async {
    if (index == _activeIndex || index < 0 || index >= _documents.length) {
      return;
    }
    await saveActive();
    _activeIndex = index;
    notifyListeners();
    _schedulePersist();
  }

  /// Mencatat posisi scroll tab tanpa membangun ulang UI.
  void recordScroll(String path, double offset) {
    if (!offset.isFinite || offset < 0) {
      return;
    }
    final index = _documents.indexWhere((doc) => doc.path == path);
    if (index < 0) {
      return;
    }
    final doc = _documents[index];
    if ((doc.scrollOffset - offset).abs() < 0.5) {
      return;
    }
    doc.scrollOffset = offset;
    _schedulePersist();
  }

  /// Menggeser tab (long-press drag) sambil menjaga tab aktif tetap aktif.
  void reorderTabs(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= _documents.length) {
      return;
    }
    final activeDoc = active;
    final reordered = reorderList<EditorDocument>(
      _documents,
      oldIndex,
      newIndex,
    );
    var same = true;
    for (var index = 0; index < reordered.length; index++) {
      if (!identical(reordered[index], _documents[index])) {
        same = false;
        break;
      }
    }
    if (same) {
      return;
    }
    _documents
      ..clear()
      ..addAll(reordered);
    _activeIndex = activeDoc == null ? -1 : _documents.indexOf(activeDoc);
    notifyListeners();
    _schedulePersist();
  }

  /// Memulihkan tab dari sesi sebelumnya.
  ///
  /// File yang sudah dihapus atau berukuran besar dilewati supaya pembukaan
  /// aplikasi tetap cepat dan tidak kehabisan memori.
  Future<void> restoreTabs() async {
    if (_restored || _documents.isNotEmpty) {
      return;
    }
    _restored = true;

    final workspaceId = _workspaceId ?? kDefaultWorkspaceId;
    final fallbackLegacy = workspaceId == kDefaultWorkspaceId;
    List<String> paths;
    int activeIndex;
    Map<String, int> cursors;
    Map<String, double> scrolls;
    try {
      paths = await store.loadTabs(
        workspaceId,
        fallbackLegacy: fallbackLegacy,
      );
      activeIndex = await store.loadActiveIndex(
        workspaceId,
        fallbackLegacy: fallbackLegacy,
      );
      cursors = await store.loadCursors(workspaceId);
      scrolls = await store.loadScrolls(workspaceId);
    } catch (error) {
      debugPrint('Gagal membaca sesi terakhir: $error');
      return;
    }
    if (paths.isEmpty) {
      return;
    }
    // Batasi jumlah tab yang dipulihkan supaya pembukaan aplikasi tetap cepat.
    final limited = paths.take(12).toList();

    final rootPath = workspace.rootPath;
    for (final path in limited) {
      if (_documents.any((doc) => doc.path == path)) {
        continue;
      }
      final remoteFile = remoteEdit?.refForLocalPath(path);
      final safMirror = safFolders?.ownsMirrorPath(path) ?? false;
      // Cermin SAF tidak dipulihkan langsung: folder asli bisa berubah saat
      // aplikasi tertutup, jadi file dibuka ulang lewat penjelajah SAF agar
      // salinan kerjanya selalu segar.
      if (safMirror) {
        continue;
      }
      // Tab dari proyek lain tidak boleh ikut terbuka, kecuali file remote
      // yang memang disimpan di luar folder proyek.
      if (remoteFile == null &&
          rootPath.isNotEmpty &&
          !_isSameOrInside(path, rootPath)) {
        continue;
      }
      try {
        final file = File(path);
        if (!await file.exists()) {
          continue;
        }
        final size = await file.length();
        if (size > FileSizeLimits.viewerBytes) {
          continue;
        }
        final text = utf8.decode(
          await file.readAsBytes(),
          allowMalformed: true,
        );
        // Tab dengan satu baris raksasa bisa membuat editor berat saat
        // pemulihan; pengguna tetap bisa membukanya lewat penampil halaman.
        if (hasLineLongerThan(text, 50000)) {
          continue;
        }
        final language = languageForPath(path);
        open(
          path: path,
          text: text,
          language: language,
          plainMode: shouldUseLightEditor(
            size: size,
            text: text,
            languageId: language.id,
          ),
          remoteFile: remoteFile,
          cursorOffset: cursors[path],
          scrollOffset: scrolls[path],
        );
      } catch (error) {
        debugPrint('Gagal memulihkan $path: $error');
      }
    }

    if (_documents.isEmpty) {
      return;
    }
    _activeIndex = activeIndex.clamp(0, _documents.length - 1);
    notifyListeners();
    _schedulePersist();
  }

  void _schedulePersist() {
    _persistTimer?.cancel();
    _persistTimer = Timer(const Duration(milliseconds: 500), () {
      unawaited(_persistNow());
    });
  }

  Map<String, int> _currentCursors() {
    final cursors = <String, int>{};
    for (final doc in _documents) {
      final selection = doc.controller.selection;
      if (selection.isValid && selection.baseOffset >= 0) {
        cursors[doc.path] = selection.baseOffset;
      }
    }
    return cursors;
  }

  Map<String, double> _currentScrolls() {
    return <String, double>{
      for (final doc in _documents)
        if (doc.scrollOffset.isFinite && doc.scrollOffset >= 0)
          doc.path: doc.scrollOffset,
    };
  }

  Future<void> _persistNow() async {
    try {
      await store.save(
        workspaceId: _workspaceId ?? kDefaultWorkspaceId,
        tabs: _documents.map((doc) => doc.path).toList(),
        activeIndex: _activeIndex,
        cursors: _currentCursors(),
        scrolls: _currentScrolls(),
      );
    } catch (error) {
      debugPrint('Gagal menyimpan sesi tab: $error');
    }
  }

  /// Menyesuaikan tab kalau file/folder di workspace diganti nama.
  void handlePathRenamed(String oldPath, String newPath) {
    var changed = false;
    for (final doc in _documents) {
      if (!_isSameOrInside(doc.path, oldPath)) {
        continue;
      }
      final updated = '$newPath${doc.path.substring(oldPath.length)}';
      final oldDocPath = doc.path;
      doc.renameTo(updated, baseNameOf(updated));

      final saved = _lastSavedText.remove(oldDocPath);
      if (saved != null) {
        _lastSavedText[updated] = saved;
      }
      final timer = _saveTimers.remove(oldDocPath);
      if (timer != null) {
        _saveTimers[updated] = timer;
      }
      changed = true;
    }
    if (changed) {
      notifyListeners();
      _schedulePersist();
    }
  }

  /// Menutup tab (tanpa menyimpan) kalau file/foldernya dihapus.
  void handlePathDeleted(String path) {
    final removed = <EditorDocument>[];
    final activeDoc = active;
    for (final doc in List<EditorDocument>.of(_documents)) {
      if (_isSameOrInside(doc.path, path)) {
        removed.add(doc);
      }
    }
    if (removed.isEmpty) {
      return;
    }

    for (final doc in removed) {
      final index = _documents.indexOf(doc);
      _saveTimers.remove(doc.path)?.cancel();
      _lastSavedText.remove(doc.path);
      doc.dispose();
      _documents.removeAt(index);
      if (index < _activeIndex) {
        _activeIndex -= 1;
      }
    }

    if (_documents.isEmpty) {
      _activeIndex = -1;
    } else if (activeDoc != null && !removed.contains(activeDoc)) {
      _activeIndex = _documents.indexOf(activeDoc);
    } else if (_activeIndex >= _documents.length) {
      _activeIndex = _documents.length - 1;
    } else if (_activeIndex < 0) {
      _activeIndex = 0;
    }

    notifyListeners();
    _schedulePersist();
  }

  bool _isSameOrInside(String path, String parent) =>
      path == parent || path.startsWith('$parent/');

  /// Dipanggil saat WorkspaceService berpindah proyek.
  void _onWorkspaceChanged() {
    final id = workspace.activeId;
    if (id == null || id == _workspaceId) {
      return;
    }
    final previousId = _workspaceId;
    _workspaceId = id;
    _persistTimer?.cancel();
    unawaited(_reloadForWorkspace(id, previousId));
  }

  /// Simpan tab proyek lama, lalu muat tab proyek baru.
  Future<void> _reloadForWorkspace(String id, String? previousId) async {
    await saveAll();
    if (_workspaceId != id) {
      // Pengguna berpindah proyek lagi saat penyimpanan berjalan.
      return;
    }

    // Pastikan daftar tab terakhir proyek lama tersimpan sebelum dilepas.
    if (previousId != null) {
      try {
        await store.save(
          workspaceId: previousId,
          tabs: _documents.map((doc) => doc.path).toList(),
          activeIndex: _activeIndex,
          cursors: _currentCursors(),
          scrolls: _currentScrolls(),
        );
      } catch (error) {
        debugPrint('Gagal menyimpan sesi tab proyek lama: $error');
      }
    }

    for (final doc in _documents) {
      _saveTimers.remove(doc.path)?.cancel();
      doc.dispose();
    }
    _documents.clear();
    _saveTimers.clear();
    _lastSavedText.clear();
    _activeIndex = -1;
    _restored = false;
    notifyListeners();

    await restoreTabs();
    if (_workspaceId == id) {
      notifyListeners();
    }
  }

  Future<void> close(int index) async {
    if (index < 0 || index >= _documents.length) {
      return;
    }

    final doc = _documents[index];
    await save(doc);
    _saveTimers.remove(doc.path)?.cancel();
    _lastSavedText.remove(doc.path);
    doc.dispose();
    _documents.removeAt(index);

    if (_documents.isEmpty) {
      _activeIndex = -1;
    } else if (index < _activeIndex) {
      _activeIndex -= 1;
    } else if (_activeIndex >= _documents.length) {
      _activeIndex = _documents.length - 1;
    }

    notifyListeners();
    _schedulePersist();
  }

  Future<void> closeAll() async {
    while (_documents.isNotEmpty) {
      await close(0);
    }
  }

  @override
  void dispose() {
    workspace.removeListener(_onWorkspaceChanged);
    _persistTimer?.cancel();
    for (final timer in _saveTimers.values) {
      timer.cancel();
    }
    _saveTimers.clear();
    for (final doc in _documents) {
      doc.dispose();
    }
    _documents.clear();
    super.dispose();
  }
}
