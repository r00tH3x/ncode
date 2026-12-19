import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/directory_copy.dart';
import '../core/file_tree_ops.dart';
import '../core/file_utils.dart';
import '../core/git_remote.dart';
import '../core/i18n.dart';
import '../core/ssh_profile.dart';
import '../core/workspace_registry.dart';
import '../models/workspace_entry.dart';
import 'saf_import_service.dart';

/// Error operasi file workspace dengan pesan yang bisa diterjemahkan UI.
class WorkspaceOperationException implements Exception {
  const WorkspaceOperationException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Mengelola folder kerja aplikasi di penyimpanan internal.
///
/// Sejak v1.14 aplikasi bisa menyimpan beberapa proyek sekaligus. Proyek
/// bawaan tetap memakai folder lama (`Ncode`) supaya file pengguna tidak
/// dipindahkan; proyek baru dibuat di `Ncode-projects/<nama>`.
class WorkspaceService extends ChangeNotifier {
  static const Set<String> _ignoredNames = <String>{
    '.git',
    '.dart_tool',
    '.idea',
    '.vscode',
    '.gradle',
    'node_modules',
    'build',
  };

  static const String _registryKey = 'workspaces_v1';
  static const String _activeKey = 'active_workspace_v1';

  SharedPreferences? _prefs;
  String _documentsPath = '';
  List<WorkspaceInfo> _workspaces = const <WorkspaceInfo>[];
  String? _activeId;

  Directory? _root;
  WorkspaceEntry? _tree;
  bool _busy = true;

  bool get isBusy => _busy;
  WorkspaceEntry? get tree => _tree;
  String get rootPath => _root?.path ?? '';
  Directory? get rootDirectory => _root;

  /// Daftar proyek, proyek bawaan selalu di urutan pertama.
  List<WorkspaceInfo> get workspaces =>
      List<WorkspaceInfo>.unmodifiable(_workspaces);

  String? get activeId => _activeId;

  WorkspaceInfo? get activeWorkspace {
    final id = _activeId;
    if (id == null) {
      return null;
    }
    for (final workspace in _workspaces) {
      if (workspace.id == id) {
        return workspace;
      }
    }
    return null;
  }

  String get activeWorkspaceName => activeWorkspace?.name ?? 'Proyek utama';

  /// Semua file (tanpa folder) untuk quick open / pencarian nama file.
  List<WorkspaceEntry> get allFiles {
    final result = <WorkspaceEntry>[];

    void walk(WorkspaceEntry entry) {
      if (entry.isDirectory) {
        for (final child in entry.children) {
          walk(child);
        }
      } else {
        result.add(entry);
      }
    }

    final root = _tree;
    if (root != null) {
      for (final child in root.children) {
        walk(child);
      }
    }
    return result;
  }

  Future<void> initialize() async {
    final documents = await getApplicationDocumentsDirectory();
    _documentsPath = documents.path;
    _prefs = await SharedPreferences.getInstance();

    final target = Directory('${documents.path}/$kDefaultWorkspaceFolder');
    final legacy = Directory('${documents.path}/Kodeku');

    // Migrasi sekali jalan dari nama folder lama. Kalau rename gagal (misalnya
    // izin), tetap pakai folder lama supaya file pengguna tidak hilang.
    var defaultDirectory = target;
    if (!await target.exists()) {
      if (await legacy.exists()) {
        try {
          await legacy.rename(target.path);
        } catch (error) {
          debugPrint('Gagal memindahkan workspace lama: $error');
          defaultDirectory = legacy;
        }
      }
      if (!await defaultDirectory.exists()) {
        await defaultDirectory.create(recursive: true);
      }
    }
    final defaultFolder = defaultDirectory.path == target.path
        ? kDefaultWorkspaceFolder
        : baseNameOf(defaultDirectory.path);

    var registry = decodeWorkspaces(_prefs?.getString(_registryKey));
    final defaultIndex =
        registry.indexWhere((workspace) => workspace.isDefault);
    if (defaultIndex < 0) {
      registry = <WorkspaceInfo>[
        defaultWorkspaceInfo().copyWith(folder: defaultFolder),
        ...registry.where(
          (workspace) =>
              !workspace.isDefault && workspace.id != kDefaultWorkspaceId,
        ),
      ];
    } else if (registry[defaultIndex].folder != defaultFolder) {
      // Folder bawaan bisa berubah kalau migrasi nama lama baru berhasil.
      registry = List<WorkspaceInfo>.of(registry);
      registry[defaultIndex] = registry[defaultIndex].copyWith(
        folder: defaultFolder,
      );
    }

    // Bersihkan sisa impor folder yang gagal/terputus, kecuali folder yang
    // sudah tercatat sebagai proyek.
    final projectsParent = Directory('$_documentsPath/$kWorkspacesFolder');
    if (await projectsParent.exists()) {
      final referenced = registry.map((workspace) => workspace.folder).toSet();
      await for (final entity in projectsParent.list()) {
        final name = baseNameOf(entity.path);
        if (entity is! Directory ||
            !name.startsWith('.import-') ||
            referenced.contains('$kWorkspacesFolder/$name')) {
          continue;
        }
        try {
          await entity.delete(recursive: true);
        } catch (_) {
          // Abaikan: sisa folder bisa dibersihkan pada pembukaan berikutnya.
        }
      }
    }

    // Pastikan folder setiap proyek masih ada. Proyek yang foldernya hilang
    // dibuat ulang supaya aplikasi tidak menunjuk ke folder yang tidak ada.
    final verified = <WorkspaceInfo>[];
    for (final workspace in registry) {
      final directory = Directory('$_documentsPath/${workspace.folder}');
      if (!await directory.exists()) {
        await directory.create(recursive: true);
      }
      verified.add(workspace);
    }
    _workspaces = verified;

    final storedActive = _prefs?.getString(_activeKey);
    _activeId = verified.any((workspace) => workspace.id == storedActive)
        ? storedActive
        : verified.first.id;

    final active = activeWorkspace ?? verified.first;
    _root = Directory('$_documentsPath/${active.folder}');
    await _persistRegistry();
    await _persistActive();

    final isEmpty = await _root!.list().isEmpty;
    if (isEmpty) {
      await _createSampleProject(_root!);
    }

    await refresh();
  }

  /// Memindahkan proyek aktif. Daftar tab lama disimpan oleh [EditorSession]
  /// secara terpisah per proyek, jadi proyek lain tidak membawa tabnya.
  Future<void> switchWorkspace(String id) async {
    final target = _workspaces.where((workspace) => workspace.id == id);
    if (target.isEmpty) {
      return;
    }
    final workspace = target.first;
    final directory = Directory('$_documentsPath/${workspace.folder}');
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }
    if (_activeId == id && _root?.path == directory.path) {
      return;
    }

    _activeId = id;
    _root = directory;
    _tree = null;
    _busy = true;
    notifyListeners();

    await _persistActive();
    await refresh();
  }

  /// Membuat proyek baru di folder `Ncode-projects` lalu mengaktifkannya.
  Future<WorkspaceInfo> createWorkspace(String name) async {
    final trimmed = name.trim();
    final safeName = trimmed.isEmpty ? 'Proyek baru' : trimmed;
    final parent = Directory('$_documentsPath/$kWorkspacesFolder');
    if (!await parent.exists()) {
      await parent.create(recursive: true);
    }

    final folderName = await _uniqueProjectFolder(safeName);
    final directory = Directory('${parent.path}/$folderName');
    await directory.create(recursive: true);
    await _writeWelcomeFile(directory, safeName);

    final workspace = WorkspaceInfo(
      id: 'ws-${DateTime.now().microsecondsSinceEpoch}',
      name: safeName,
      folder: '$kWorkspacesFolder/$folderName',
    );
    _workspaces = <WorkspaceInfo>[..._workspaces, workspace];
    notifyListeners();
    await _persistRegistry();
    await switchWorkspace(workspace.id);
    return workspace;
  }

  /// Meng-clone repositori Git remote menjadi proyek baru lalu membukanya.
  ///
  /// Folder proyek dibuat dengan nama unik; kalau clone gagal folder itu
  /// dihapus lagi supaya tidak meninggalkan proyek kosong/rusak.
  Future<WorkspaceInfo> createClonedWorkspace({
    required String name,
    required String url,
    GitRemoteCredentials credentials = const GitRemoteCredentials(),
    SshProfile? sshProfile,
    Map<String, String> knownHosts = const <String, String>{},
    int? depth,
  }) async {
    final trimmed = name.trim();
    final displayName = trimmed.isEmpty ? repoNameFromUrl(url) : trimmed;
    final parent = Directory('$_documentsPath/$kWorkspacesFolder');
    if (!await parent.exists()) {
      await parent.create(recursive: true);
    }

    final folderName = await _uniqueProjectFolder(displayName);
    final directory = Directory('${parent.path}/$folderName');
    await directory.create(recursive: true);
    try {
      await cloneRepository(
        targetPath: directory.path,
        url: url,
        credentials: credentials,
        sshProfile: sshProfile,
        knownHosts: knownHosts,
        depth: depth,
      );
    } catch (error) {
      await _deleteQuietly(directory);
      rethrow;
    }

    final workspace = WorkspaceInfo(
      id: 'ws-${DateTime.now().microsecondsSinceEpoch}',
      name: displayName,
      folder: '$kWorkspacesFolder/$folderName',
    );
    _workspaces = <WorkspaceInfo>[..._workspaces, workspace];
    notifyListeners();
    await _persistRegistry();
    await switchWorkspace(workspace.id);
    return workspace;
  }

  /// Memilih folder lewat SAF lalu menyalin isinya menjadi proyek baru.
  ///
  /// Folder sumber tidak diubah. Pengguna bisa menamai ulang proyek setelah
  /// dibuat; nama awal mengikuti nama folder yang dipilih.
  Future<WorkspaceInfo?> createWorkspaceFromFolder() async {
    if (!SafImportService.isSupported) {
      throw UnsupportedError('SAF import is only available on Android');
    }

    final parent = Directory('$_documentsPath/$kWorkspacesFolder');
    if (!await parent.exists()) {
      await parent.create(recursive: true);
    }
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final staging = Directory('${parent.path}/.import-$stamp');
    await staging.create(recursive: true);

    SafFolderResult? picked;
    try {
      picked = await SafImportService.pickAndImportFolder(staging.path);
    } on MissingPluginException {
      await _deleteQuietly(staging);
      throw UnsupportedError('SAF import is only available on Android');
    } catch (_) {
      await _deleteQuietly(staging);
      rethrow;
    }
    if (picked == null) {
      await _deleteQuietly(staging);
      return null;
    }

    final pickedName = picked.name.trim();
    final displayName = pickedName.isEmpty ? 'Proyek impor' : pickedName;
    var folderName = await _uniqueProjectFolder(displayName);
    var target = Directory('${parent.path}/$folderName');
    try {
      await staging.rename(target.path);
    } on FileSystemException {
      // Biasanya rename dalam folder yang sama selalu berhasil. Kalau gagal,
      // pakai folder staging apa adanya agar file hasil salinan tidak hilang.
      folderName = baseNameOf(staging.path);
      target = staging;
    }

    if (await target.list().isEmpty) {
      await _writeWelcomeFile(target, displayName);
    }

    final workspace = WorkspaceInfo(
      id: 'ws-${DateTime.now().microsecondsSinceEpoch}',
      name: displayName,
      folder: '$kWorkspacesFolder/$folderName',
    );
    _workspaces = <WorkspaceInfo>[..._workspaces, workspace];
    notifyListeners();
    await _persistRegistry();
    await switchWorkspace(workspace.id);
    return workspace;
  }

  /// Menduplikasi proyek beserta isinya ke folder proyek baru.
  ///
  /// Folder `.git`, `node_modules`, `build`, dan folder sejenis dilewati.
  /// Proyek hasil salinan langsung dibuka.
  Future<WorkspaceInfo?> duplicateWorkspace(String id) async {
    WorkspaceInfo? source;
    for (final workspace in _workspaces) {
      if (workspace.id == id) {
        source = workspace;
        break;
      }
    }
    if (source == null) {
      return null;
    }

    final sourceDirectory = Directory('$_documentsPath/${source.folder}');
    if (!await sourceDirectory.exists()) {
      return null;
    }

    final parent = Directory('$_documentsPath/$kWorkspacesFolder');
    if (!await parent.exists()) {
      await parent.create(recursive: true);
    }
    final displayName = AppStrings.current.translate(
      '{name} (salinan)',
      <String, Object?>{'name': source.name},
    );
    final folderName = await _uniqueProjectFolder(displayName);
    final target = Directory('${parent.path}/$folderName');
    await target.create(recursive: true);

    try {
      await copyDirectoryContents(
        sourceDirectory,
        target,
        ignoredNames: _ignoredNames,
      );
    } catch (error) {
      await _deleteQuietly(target);
      rethrow;
    }

    final workspace = WorkspaceInfo(
      id: 'ws-${DateTime.now().microsecondsSinceEpoch}',
      name: displayName,
      folder: '$kWorkspacesFolder/$folderName',
    );
    _workspaces = <WorkspaceInfo>[..._workspaces, workspace];
    notifyListeners();
    await _persistRegistry();
    await switchWorkspace(workspace.id);
    return workspace;
  }

  /// Nama folder unik untuk proyek baru, memperhitungkan folder di disk yang
  /// belum tercatat di registri.
  Future<String> _uniqueProjectFolder(String name) async {
    final existing = <String>{
      for (final workspace in _workspaces)
        if (workspace.folder.startsWith('$kWorkspacesFolder/'))
          workspace.folder.substring(kWorkspacesFolder.length + 1),
    };
    final parent = Directory('$_documentsPath/$kWorkspacesFolder');
    if (await parent.exists()) {
      await for (final entity in parent.list()) {
        existing.add(baseNameOf(entity.path));
      }
    }
    return uniqueWorkspaceFolder(existing, name);
  }

  Future<void> _deleteQuietly(Directory directory) async {
    try {
      if (await directory.exists()) {
        await directory.delete(recursive: true);
      }
    } catch (_) {
      // Abaikan: folder sementara dibersihkan saat aplikasi dibuka lagi.
    }
  }

  Future<void> renameWorkspace(String id, String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      return;
    }
    final index = _workspaces.indexWhere((workspace) => workspace.id == id);
    if (index < 0 || _workspaces[index].name == trimmed) {
      return;
    }
    final next = List<WorkspaceInfo>.of(_workspaces);
    next[index] = _workspaces[index].copyWith(name: trimmed);
    _workspaces = next;
    notifyListeners();
    await _persistRegistry();
  }

  /// Menghapus proyek beserta foldernya. Proyek bawaan tidak bisa dihapus.
  Future<bool> deleteWorkspace(String id) async {
    final index = _workspaces.indexWhere((workspace) => workspace.id == id);
    if (index < 0 || _workspaces[index].isDefault) {
      return false;
    }
    final target = _workspaces[index];
    if (_activeId == id) {
      await switchWorkspace(kDefaultWorkspaceId);
    }
    try {
      final directory = Directory('$_documentsPath/${target.folder}');
      if (await directory.exists()) {
        await directory.delete(recursive: true);
      }
    } catch (error) {
      debugPrint('Gagal menghapus proyek: $error');
      return false;
    }

    _workspaces = _workspaces.where((workspace) => workspace.id != id).toList();
    notifyListeners();
    await _persistRegistry();
    return true;
  }

  Future<void> _writeWelcomeFile(Directory directory, String name) async {
    final file = File('${directory.path}/README.md');
    if (await file.exists()) {
      return;
    }
    await file.writeAsString(
      '# $name\n\n'
      'Proyek ini dibuat dari Ncode.\n\n'
      '- Ketuk file untuk membuka editor.\n'
      '- Tahan file/folder untuk mengganti nama atau menghapus.\n'
      '- Gunakan menu untuk impor, template, atau ekspor ZIP.\n\n'
      'This project was created with Ncode. Tap a file to edit it, hold for '
      'rename/delete, and use the menu to import, apply a template, or export '
      'a ZIP.\n',
    );
  }

  Future<void> _persistRegistry() async {
    final prefs = _prefs;
    if (prefs == null) {
      return;
    }
    await prefs.setString(_registryKey, encodeWorkspaces(_workspaces));
  }

  Future<void> _persistActive() async {
    final prefs = _prefs;
    if (prefs == null) {
      return;
    }
    final id = _activeId;
    if (id == null) {
      await prefs.remove(_activeKey);
    } else {
      await prefs.setString(_activeKey, id);
    }
  }

  Future<void> refresh() async {
    _busy = true;
    notifyListeners();

    final root = _root;
    if (root == null) {
      _busy = false;
      notifyListeners();
      return;
    }

    try {
      _tree = await _buildTree(root, '');
    } catch (error) {
      debugPrint('Gagal membaca workspace: $error');
      _tree = null;
    }

    _busy = false;
    notifyListeners();
  }

  Future<WorkspaceEntry> _buildTree(
    FileSystemEntity entity,
    String relativePath,
  ) async {
    final name = baseNameOf(entity.path);
    final stat = await entity.stat();

    if (stat.type != FileSystemEntityType.directory) {
      return WorkspaceEntry(
        name: name,
        path: entity.path,
        relativePath: relativePath,
        isDirectory: false,
        size: stat.size,
        children: const <WorkspaceEntry>[],
      );
    }

    final children = <WorkspaceEntry>[];
    final list = await Directory(entity.path).list().toList();

    list.sort((a, b) {
      final aIsDir = a is Directory;
      final bIsDir = b is Directory;
      if (aIsDir != bIsDir) {
        return aIsDir ? -1 : 1;
      }
      return baseNameOf(a.path)
          .toLowerCase()
          .compareTo(baseNameOf(b.path).toLowerCase());
    });

    for (final child in list) {
      final childName = baseNameOf(child.path);
      if (_ignoredNames.contains(childName) ||
          childName.startsWith('.impor-') ||
          childName.startsWith('.ncode-')) {
        continue;
      }
      final childRelative =
          relativePath.isEmpty ? childName : '$relativePath/$childName';
      children.add(await _buildTree(child, childRelative));
    }

    return WorkspaceEntry(
      name: name,
      path: entity.path,
      relativePath: relativePath,
      isDirectory: true,
      size: 0,
      children: children,
    );
  }

  String _sanitizeName(String name) {
    final cleaned = name.replaceAll(RegExp(r'[/\\]'), '').trim();
    // "." dan ".." bukan nama item yang sah dan bisa menunjuk folder induk.
    if (cleaned == '.' || cleaned == '..') {
      return '';
    }
    return cleaned;
  }

  Future<String> _uniquePath(String dirPath, String name) async {
    final sanitized = _sanitizeName(name);
    final base = sanitized.isEmpty ? 'tanpa-nama' : sanitized;

    var candidate = base;
    var counter = 1;

    while (await File('$dirPath/$candidate').exists() ||
        await Directory('$dirPath/$candidate').exists()) {
      final dot = base.lastIndexOf('.');
      if (dot > 0) {
        candidate = '${base.substring(0, dot)}($counter)${base.substring(dot)}';
      } else {
        candidate = '$base($counter)';
      }
      counter++;
    }

    return '$dirPath/$candidate';
  }

  Future<void> _ensureTargetDirectory(String targetDir) async {
    if (!_isInsideWorkspace(targetDir)) {
      throw const WorkspaceOperationException(
        'Tujuan harus berada di dalam proyek',
      );
    }
    final type = await FileSystemEntity.type(targetDir, followLinks: false);
    if (type == FileSystemEntityType.notFound) {
      throw const WorkspaceOperationException('Folder tujuan tidak ditemukan');
    }
    if (type != FileSystemEntityType.directory) {
      throw const WorkspaceOperationException('Tujuan bukan folder');
    }
  }

  Future<String> createFile(String dirPath, String name) async {
    await _ensureTargetDirectory(dirPath);
    final path = await _uniquePath(dirPath, name);
    await File(path).writeAsString(_starterContent(path));
    await refresh();
    return path;
  }

  Future<String> createFolder(String dirPath, String name) async {
    await _ensureTargetDirectory(dirPath);
    final path = await _uniquePath(dirPath, name);
    await Directory(path).create(recursive: true);
    await refresh();
    return path;
  }

  Future<String> renameEntry(String path, String newName) async {
    final sanitized = _sanitizeName(newName);
    if (sanitized.isEmpty) {
      return path;
    }

    final parent = File(path).parent.path;
    final target = '$parent/$sanitized';
    if (target == path) {
      return path;
    }
    if (await File(target).exists() || await Directory(target).exists()) {
      throw const WorkspaceOperationException('Nama sudah dipakai');
    }

    if (await File(path).exists()) {
      final moved = await File(path).rename(target);
      await refresh();
      return moved.path;
    }

    final moved = await Directory(path).rename(target);
    await refresh();
    return moved.path;
  }

  Future<String> _uniqueCopyPath(String dirPath, String name) async {
    var candidate = name;
    var counter = 1;
    while (await FileSystemEntity.type(
          '$dirPath/$candidate',
          followLinks: false,
        ) !=
        FileSystemEntityType.notFound) {
      final dot = name.lastIndexOf('.');
      if (dot > 0) {
        candidate = '${name.substring(0, dot)}($counter)${name.substring(dot)}';
      } else {
        candidate = '$name($counter)';
      }
      counter++;
    }
    return '$dirPath/$candidate';
  }

  bool _isInsideWorkspace(String path) {
    final root = _root?.path;
    if (root == null || root.isEmpty) {
      return false;
    }
    return isSameOrDescendantPath(path, root);
  }

  Future<FileSystemEntityType> _entryType(String path) async {
    final root = _root?.path;
    if (root == null || root.isEmpty || path == root) {
      return FileSystemEntityType.notFound;
    }
    if (!_isInsideWorkspace(path)) {
      return FileSystemEntityType.notFound;
    }
    return FileSystemEntity.type(path, followLinks: false);
  }

  Future<void> _validateDestination(
    String targetDir, {
    required String sourcePath,
    required bool sourceIsDirectory,
    required bool forMove,
  }) async {
    await _ensureTargetDirectory(targetDir);
    if (sourceIsDirectory && isSameOrDescendantPath(targetDir, sourcePath)) {
      throw WorkspaceOperationException(
        forMove
            ? 'Folder tidak bisa dipindahkan ke dalam dirinya sendiri'
            : 'Folder tidak bisa disalin ke dalam dirinya sendiri',
      );
    }
  }

  /// Memindahkan file atau folder ke [targetDir] di dalam proyek yang sama.
  Future<String> moveEntry(String path, String targetDir) async {
    final type = await _entryType(path);
    if (type != FileSystemEntityType.file &&
        type != FileSystemEntityType.directory) {
      throw const WorkspaceOperationException('Item tidak ditemukan');
    }
    final isDirectory = type == FileSystemEntityType.directory;
    await _validateDestination(
      targetDir,
      sourcePath: path,
      sourceIsDirectory: isDirectory,
      forMove: true,
    );

    final parent = parentDirectoryOf(path);
    if (parent == targetDir) {
      return path;
    }
    final target = '$targetDir/${baseNameOf(path)}';
    final existing = await FileSystemEntity.type(target, followLinks: false);
    if (existing != FileSystemEntityType.notFound) {
      throw const WorkspaceOperationException(
        'Nama sudah dipakai di folder tujuan',
      );
    }

    if (isDirectory) {
      await Directory(path).rename(target);
    } else {
      await File(path).rename(target);
    }
    await refresh();
    return target;
  }

  /// Menyalin file atau folder ke [targetDir] di dalam proyek yang sama.
  ///
  /// Kalau nama sudah dipakai di folder tujuan, nama salinan diberi akhiran
  /// unik `(1)`, `(2)`, dst. Folder sistem yang diabaikan pohon proyek
  /// (`.git`, `node_modules`, `build`, dll.) tidak ikut disalin.
  Future<String> copyEntry(String path, String targetDir) async {
    final type = await _entryType(path);
    if (type != FileSystemEntityType.file &&
        type != FileSystemEntityType.directory) {
      throw const WorkspaceOperationException('Item tidak ditemukan');
    }
    final isDirectory = type == FileSystemEntityType.directory;
    await _validateDestination(
      targetDir,
      sourcePath: path,
      sourceIsDirectory: isDirectory,
      forMove: false,
    );

    final target = await _uniqueCopyPath(targetDir, baseNameOf(path));
    if (isDirectory) {
      final targetDirectory = Directory(target);
      try {
        await copyDirectoryContents(
          Directory(path),
          targetDirectory,
          ignoredNames: _ignoredNames,
        );
      } catch (_) {
        try {
          if (await targetDirectory.exists()) {
            await targetDirectory.delete(recursive: true);
          }
        } catch (_) {
          // Abaikan kegagalan pembersihan supaya error asli yang tampil.
        }
        rethrow;
      }
    } else {
      await File(path).copy(target);
    }
    await refresh();
    return target;
  }

  Future<void> deleteEntry(String path) async {
    if (await File(path).exists()) {
      await File(path).delete();
    } else if (await Directory(path).exists()) {
      await Directory(path).delete(recursive: true);
    }
    await refresh();
  }

  Future<String> readText(String path) => File(path).readAsString();

  Future<void> writeText(String path, String text) async {
    final file = File(path);
    if (!await file.exists()) {
      await file.create(recursive: true);
    }
    await file.writeAsString(text, flush: true);
  }

  Future<void> createSampleProject() async {
    final root = _root;
    if (root == null) {
      return;
    }
    await _createSampleProject(root);
    await refresh();
  }

  Future<void> _createSampleProject(Directory root) async {
    final folderPath = await _uniquePath(root.path, 'Contoh');
    final folder = Directory(folderPath);
    await folder.create(recursive: true);
    await File('${folder.path}/index.html').writeAsString(_sampleHtml);
    await File('${folder.path}/style.css').writeAsString(_sampleCss);
    await File('${folder.path}/app.js').writeAsString(_sampleJs);
  }

  String _starterContent(String path) {
    final name = baseNameOf(path).toLowerCase();
    if (name.endsWith('.html') || name.endsWith('.htm')) {
      return _htmlStarter;
    }
    if (name.endsWith('.css')) {
      return _cssStarter;
    }
    if (name.endsWith('.js')) {
      return _jsStarter;
    }
    return '';
  }

  static const String _htmlStarter = '''<!DOCTYPE html>
<html lang="id">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>Halaman Baru</title>
  <link rel="stylesheet" href="style.css" />
</head>
<body>
  <h1>Halo dunia</h1>
  <script src="script.js"></script>
</body>
</html>
''';

  static const String _cssStarter = '''body {
  margin: 0;
  padding: 24px;
  font-family: system-ui, sans-serif;
  line-height: 1.6;
}
''';

  static const String _jsStarter = '''console.log('Halo dari Ncode!');
''';

  static const String _sampleHtml = '''<!DOCTYPE html>
<html lang="id">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>Contoh Ncode</title>
  <link rel="stylesheet" href="style.css" />
</head>
<body>
  <main class="kartu">
    <h1>Halo, ini Ncode 👋</h1>
    <p>Edit file ini, lalu lihat perubahan langsung di live preview.</p>
    <button id="tombol">Klik saya</button>
    <p id="hasil"></p>
  </main>
  <script src="app.js"></script>
</body>
</html>
''';

  static const String _sampleCss = ''':root {
  color-scheme: light dark;
}

body {
  margin: 0;
  min-height: 100vh;
  display: flex;
  align-items: center;
  justify-content: center;
  font-family: system-ui, sans-serif;
  background: linear-gradient(135deg, #0f172a, #1e3a8a);
  color: #f8fafc;
}

.kartu {
  width: min(90vw, 420px);
  padding: 28px;
  border-radius: 20px;
  background: rgba(255, 255, 255, 0.08);
  border: 1px solid rgba(255, 255, 255, 0.18);
  backdrop-filter: blur(12px);
  text-align: center;
}

button {
  padding: 12px 22px;
  border: none;
  border-radius: 999px;
  background: #38bdf8;
  color: #0f172a;
  font-weight: 700;
  font-size: 15px;
}
''';

  static const String _sampleJs =
      '''const tombol = document.querySelector('#tombol');
const hasil = document.querySelector('#hasil');
let jumlah = 0;

tombol.addEventListener('click', () => {
  jumlah += 1;
  hasil.textContent = 'Kamu klik ' + jumlah + ' kali';
});
''';
}
