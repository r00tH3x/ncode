/// Nama file dari sebuah path.
String baseNameOf(String path) {
  final parts = path.split(RegExp(r'[/\\]'));
  return parts.isEmpty ? path : parts.last;
}

/// Ukuran file dalam bentuk yang enak dibaca.
String formatFileSize(int bytes) {
  if (bytes < 1024) {
    return '$bytes B';
  }
  if (bytes < 1024 * 1024) {
    return '${(bytes / 1024).toStringAsFixed(1)} KB';
  }
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

/// Indentasi awal (spasi/tab) dari sebuah baris.
String leadingWhitespace(String line) {
  final match = RegExp(r'^[ \t]*').firstMatch(line);
  return match?.group(0) ?? '';
}
