/// Aturan path untuk akses workspace plugin (read-only).
///
/// Fungsi di sini murni Dart supaya bisa diuji tanpa perangkat Android.
library;

/// Menormalkan path relatif yang dikirim script plugin.
///
/// Mengembalikan `null` bila path absolut, mengandung `..`, atau kosong.
/// Pemisah `\` diterima dan diubah menjadi `/` agar script lintas platform
/// tidak gagal hanya karena gaya penulisan path.
String? pluginWorkspacePath(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) {
    return null;
  }
  final normalized = trimmed.replaceAll('\\', '/');
  if (normalized.startsWith('/') || normalized.contains(':')) {
    return null;
  }
  final parts = <String>[];
  for (final segment in normalized.split('/')) {
    if (segment.isEmpty || segment == '.') {
      continue;
    }
    if (segment == '..') {
      return null;
    }
    parts.add(segment);
  }
  if (parts.isEmpty) {
    return null;
  }
  return parts.join('/');
}
