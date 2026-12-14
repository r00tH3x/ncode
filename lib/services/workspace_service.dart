import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../core/file_utils.dart';
import '../models/workspace_entry.dart';

/// Mengelola folder kerja aplikasi di penyimpanan internal.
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

  Directory? _root;
  WorkspaceEntry? _tree;
  bool _busy = true;

  bool get isBusy => _busy;
  WorkspaceEntry? get tree => _tree;
  String get rootPath => _root?.path ?? '';
  Directory? get rootDirectory => _root;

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
    final target = Directory('${documents.path}/Ncode');
    final legacy = Directory('${documents.path}/Kodeku');

    // Migrasi sekali jalan dari nama folder lama. Kalau rename gagal (misalnya
    // izin), tetap pakai folder lama supaya file pengguna tidak hilang.
    var directory = target;
    if (!await target.exists()) {
      if (await legacy.exists()) {
        try {
          await legacy.rename(target.path);
        } catch (error) {
          debugPrint('Gagal memindahkan workspace lama: $error');
          directory = legacy;
        }
      }
      if (!await directory.exists()) {
        await directory.create(recursive: true);
      }
    }
    _root = directory;

    final isEmpty = await directory.list().isEmpty;
    if (isEmpty) {
      await _createSampleProject(directory);
    }

    await refresh();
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
    return name.replaceAll(RegExp(r'[/\\]'), '').trim();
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

  Future<String> createFile(String dirPath, String name) async {
    final path = await _uniquePath(dirPath, name);
    await File(path).writeAsString(_starterContent(path));
    await refresh();
    return path;
  }

  Future<String> createFolder(String dirPath, String name) async {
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
      throw FileSystemException('Nama sudah dipakai', target);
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
