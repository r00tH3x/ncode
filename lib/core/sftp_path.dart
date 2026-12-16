/// Utilitas path remote gaya POSIX untuk SFTP.
library;

/// Menormalkan path remote: selalu diawali `/`, tanpa `//`, `.`, atau `..`
/// yang menggantung.
String normalizeSftpPath(String path) {
  final parts = <String>[];
  for (final segment in path.trim().split('/')) {
    if (segment.isEmpty || segment == '.') {
      continue;
    }
    if (segment == '..') {
      if (parts.isNotEmpty) {
        parts.removeLast();
      }
      continue;
    }
    parts.add(segment);
  }
  return '/${parts.join('/')}';
}

/// Menggabungkan direktori [base] dengan [name].
String joinSftpPath(String base, String name) {
  if (name.startsWith('/')) {
    return normalizeSftpPath(name);
  }
  return normalizeSftpPath('$base/$name');
}

/// Direktori induk dari [path]; root tetap root.
String parentSftpPath(String path) {
  final normalized = normalizeSftpPath(path);
  if (normalized == '/') {
    return '/';
  }
  final parts = normalized.split('/').where((part) => part.isNotEmpty).toList();
  if (parts.isEmpty) {
    return '/';
  }
  parts.removeLast();
  return '/${parts.join('/')}';
}

/// Nama entri terakhir; root menghasilkan `/`.
String sftpBaseName(String path) {
  final normalized = normalizeSftpPath(path);
  if (normalized == '/') {
    return '/';
  }
  final parts = normalized.split('/').where((part) => part.isNotEmpty).toList();
  return parts.isEmpty ? '/' : parts.last;
}

bool isSftpRoot(String path) => normalizeSftpPath(path) == '/';
