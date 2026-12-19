/// Utilitas murni untuk operasi pohon file workspace (pindah/salin).
library;

import '../models/workspace_entry.dart';

String _stripTrailingSlash(String path) {
  if (path.length > 1 && path.endsWith('/')) {
    return path.substring(0, path.length - 1);
  }
  return path;
}

/// True kalau [path] sama dengan [ancestor] atau berada di dalamnya.
bool isSameOrDescendantPath(String path, String ancestor) {
  final normalizedPath = _stripTrailingSlash(path);
  final normalizedAncestor = _stripTrailingSlash(ancestor);
  return normalizedPath == normalizedAncestor ||
      normalizedPath.startsWith('$normalizedAncestor/');
}

/// Folder induk dari sebuah path absolut/relatif, atau string kosong.
String parentDirectoryOf(String path) {
  final normalized = _stripTrailingSlash(path);
  final index = normalized.lastIndexOf('/');
  if (index < 0) {
    return '';
  }
  if (index == 0) {
    return '/';
  }
  return normalized.substring(0, index);
}

/// Satu pilihan folder tujuan di lembar pindah/salin.
class FolderDestination {
  const FolderDestination({
    required this.path,
    required this.depth,
    required this.relativePath,
  });

  final String path;
  final int depth;

  /// Path relatif terhadap akar proyek; kosong berarti akar proyek.
  final String relativePath;

  bool get isRoot => relativePath.isEmpty;
}

/// Semua folder yang bisa dipilih sebagai tempat membuat item baru.
///
/// Akar proyek selalu berada di urutan pertama, lalu subfolder mengikuti
/// urutan pohon (kedalaman tercatat untuk indentasi tampilan).
List<FolderDestination> buildFolderChoices({
  required String rootPath,
  required WorkspaceEntry? tree,
}) {
  final root = _stripTrailingSlash(rootPath);
  if (root.isEmpty) {
    return const <FolderDestination>[];
  }
  final result = <FolderDestination>[
    FolderDestination(path: root, depth: 0, relativePath: ''),
  ];

  void walk(WorkspaceEntry node, int childDepth) {
    for (final child in node.children) {
      if (!child.isDirectory) {
        continue;
      }
      result.add(
        FolderDestination(
          path: child.path,
          depth: childDepth,
          relativePath: child.relativePath,
        ),
      );
      walk(child, childDepth + 1);
    }
  }

  if (tree != null) {
    walk(tree, 1);
  }
  return result;
}

/// Menyusun daftar folder tujuan yang valid untuk memindahkan/menyalin item.
///
/// - Folder sumber dan semua turunannya tidak boleh menjadi tujuan.
/// - Untuk pemindahan, folder induk saat ini dilewati karena tidak ada efek.
/// - Akar proyek selalu tersedia kecuali sedang memindahkan item yang sudah
///   berada di akar.
List<FolderDestination> buildFolderDestinations({
  required String rootPath,
  required WorkspaceEntry? tree,
  required String sourcePath,
  required bool sourceIsDirectory,
  required bool forMove,
}) {
  final root = _stripTrailingSlash(rootPath);
  if (root.isEmpty) {
    return const <FolderDestination>[];
  }
  final parent = parentDirectoryOf(sourcePath);
  final result = <FolderDestination>[];

  if (!(forMove && root == parent)) {
    result.add(FolderDestination(path: root, depth: 0, relativePath: ''));
  }

  void walk(WorkspaceEntry node, int childDepth) {
    for (final child in node.children) {
      if (!child.isDirectory) {
        continue;
      }
      if (sourceIsDirectory && isSameOrDescendantPath(child.path, sourcePath)) {
        continue;
      }
      // Folder induk item tidak perlu dijadikan tujuan (tidak ada efek),
      // tetapi subfolder di dalamnya tetap boleh dipilih.
      if (!(forMove && child.path == parent)) {
        result.add(
          FolderDestination(
            path: child.path,
            depth: childDepth,
            relativePath: child.relativePath,
          ),
        );
      }
      walk(child, childDepth + 1);
    }
  }

  if (tree != null) {
    walk(tree, 1);
  }
  return result;
}
