/// Perhitungan baris untuk fitur "Lompat ke baris" dan status editor.
///
/// Semua offset memakai indeks karakter Dart (bukan byte).
library;

/// Jumlah baris logis. Teks kosong dihitung satu baris, dan teks yang diakhiri
/// newline punya satu baris kosong di akhir (seperti editor pada umumnya).
int lineCount(String text) {
  var count = 1;
  for (var i = 0; i < text.length; i++) {
    if (text.codeUnitAt(i) == 0x0A) {
      count++;
    }
  }
  return count;
}

/// Offset awal [line] (1-based). Mengembalikan -1 kalau baris di luar teks.
int offsetForLine(String text, int line) {
  if (line <= 1) {
    return 0;
  }
  if (line > lineCount(text)) {
    return -1;
  }
  var current = 1;
  var index = 0;
  while (current < line) {
    final next = text.indexOf('\n', index);
    if (next < 0) {
      return -1;
    }
    index = next + 1;
    current++;
  }
  return index;
}

/// Nomor baris (1-based) untuk [offset].
int lineOfOffset(String text, int offset) {
  final limit = offset.clamp(0, text.length);
  var line = 1;
  for (var i = 0; i < limit; i++) {
    if (text.codeUnitAt(i) == 0x0A) {
      line++;
    }
  }
  return line;
}

/// Nomor kolom (1-based) untuk [offset].
int columnOfOffset(String text, int offset) {
  final limit = offset.clamp(0, text.length);
  final lineStart = limit == 0 ? 0 : text.lastIndexOf('\n', limit - 1) + 1;
  return limit - lineStart + 1;
}
