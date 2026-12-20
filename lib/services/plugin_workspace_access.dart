import 'dart:convert';
import 'dart:io';

import '../core/file_tree_ops.dart';
import '../core/plugin_script.dart';
import '../core/plugin_workspace.dart';
import 'workspace_service.dart';

/// Akses workspace read-only untuk plugin sandbox.
///
/// Hanya file di dalam proyek aktif yang bisa dibaca, tanpa symlink, tanpa
/// file biner, dan dengan batas ukuran. Tidak ada operasi tulis, hapus, atau
/// akses jaringan di sini.
class PluginWorkspaceAccess {
  PluginWorkspaceAccess(this.workspace);

  final WorkspaceService workspace;

  /// Path relatif semua file proyek, dibatasi [kPluginScriptMaxWorkspaceFiles].
  List<String> listFiles() {
    final result = <String>[];
    for (final entry in workspace.allFiles) {
      final path = entry.relativePath.replaceAll('\\', '/');
      if (path.isEmpty) {
        continue;
      }
      result.add(path);
      if (result.length >= kPluginScriptMaxWorkspaceFiles) {
        break;
      }
    }
    return result;
  }

  /// Isi teks file relatif, atau `null` bila tidak aman/tidak ada/biner.
  String? readText(String rawPath) {
    final relative = pluginWorkspacePath(rawPath);
    final root = workspace.rootPath;
    if (relative == null || root.isEmpty) {
      return null;
    }
    final path = '$root/$relative';
    if (!isSameOrDescendantPath(path, root)) {
      return null;
    }
    try {
      // Resolusi symlink menutup celah path yang tampak di dalam proyek tapi
      // menunjuk ke luar (termasuk symlink di folder perantara).
      final resolvedRoot = Directory(root).resolveSymbolicLinksSync();
      final resolvedPath = File(path).resolveSymbolicLinksSync();
      if (!isSameOrDescendantPath(resolvedPath, resolvedRoot)) {
        return null;
      }
      if (FileSystemEntity.typeSync(resolvedPath, followLinks: false) !=
          FileSystemEntityType.file) {
        return null;
      }
      final file = File(resolvedPath);
      final length = file.lengthSync();
      if (length > kPluginScriptMaxWorkspaceReadChars) {
        return null;
      }
      final bytes = file.readAsBytesSync();
      if (_looksBinary(bytes)) {
        return null;
      }
      return utf8.decode(bytes, allowMalformed: true);
    } catch (_) {
      return null;
    }
  }

  bool _looksBinary(List<int> bytes) {
    final limit = bytes.length < 8000 ? bytes.length : 8000;
    for (var i = 0; i < limit; i++) {
      if (bytes[i] == 0) {
        return true;
      }
    }
    return false;
  }
}
