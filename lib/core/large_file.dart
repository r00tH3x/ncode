import 'dart:convert';
import 'dart:typed_data';

/// Batas ukuran file untuk tiap mode buka.
class FileSizeLimits {
  const FileSizeLimits._();

  /// Di atas ini, editor dibuka dalam *mode ringan*: tanpa highlight,
  /// tanpa autocomplete, dan tanpa outline.
  static const int lightEditorBytes = 1024 * 1024; // 1 MB

  /// Di atas ini, file dibuka di penampil file besar (halaman, hanya baca).
  static const int viewerBytes = 5 * 1024 * 1024; // 5 MB

  /// Ukuran halaman penampil file besar.
  static const int viewerPageBytes = 256 * 1024; // 256 KB
}

/// Satu potongan teks yang sudah selaras baris.
class TextChunk {
  const TextChunk({
    required this.start,
    required this.next,
    required this.text,
    required this.truncated,
  });

  /// Offset byte baris pertama pada potongan ini.
  final int start;

  /// Offset byte untuk potongan berikutnya.
  final int next;

  /// Teks yang siap ditampilkan.
  final String text;

  /// True kalau ada baris yang dipotong karena halaman habis.
  final bool truncated;

  bool get isEmpty => text.isEmpty;
}

/// Memotong [bytes] (mulai dari [offset]) menjadi potongan selaras baris.
///
/// Halaman selalu dimulai tepat setelah newline sebelumnya, supaya baris tidak
/// tampil setengah. Kalau halaman belum mencapai akhir file, bagian setelah
/// newline terakhir juga dipotong dan akan muncul di halaman berikutnya.
TextChunk chunkText(Uint8List bytes, int offset, int fileLength) {
  if (bytes.isEmpty) {
    return TextChunk(start: offset, next: offset, text: '', truncated: false);
  }

  var begin = 0;
  if (offset > 0) {
    final newline = bytes.indexOf(0x0A); // '\n'
    if (newline < 0) {
      // Satu baris lebih panjang dari halaman: tampilkan apa adanya.
      return TextChunk(
        start: offset,
        next: offset + bytes.length,
        text: utf8.decode(bytes, allowMalformed: true),
        truncated: true,
      );
    }
    begin = newline + 1;
  }

  final reachedEnd = offset + bytes.length >= fileLength;

  var end = bytes.length;
  var next = offset + bytes.length;
  var truncated = false;
  if (!reachedEnd) {
    final lastNewline = bytes.lastIndexOf(0x0A);
    if (lastNewline >= begin) {
      end = lastNewline;
      next = offset + lastNewline + 1;
      truncated = true;
    } else {
      truncated = true;
    }
  }

  final slice = Uint8List.sublistView(bytes, begin, end);
  return TextChunk(
    start: offset + begin,
    next: next,
    text: utf8.decode(slice, allowMalformed: true),
    truncated: truncated,
  );
}

/// Ukuran file yang enak dibaca manusia (mis. `63,4 MB`).
String formatByteSize(int bytes) {
  if (bytes < 1024) {
    return '$bytes B';
  }
  const units = <String>['KB', 'MB', 'GB', 'TB'];
  var value = bytes / 1024;
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  final text = value >= 100
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(1).replaceAll('.', ',');
  return '$text ${units[unit]}';
}

/// Rentang (mulai, selesai) kemunculan [term] di [line], tanpa peduli besar
/// kecil huruf.
List<(int, int)> highlightRanges(String line, String term) {
  if (term.isEmpty || line.isEmpty) {
    return const <(int, int)>[];
  }
  final haystack = line.toLowerCase();
  final needle = term.toLowerCase();
  final ranges = <(int, int)>[];
  var start = 0;
  while (true) {
    final index = haystack.indexOf(needle, start);
    if (index < 0) {
      break;
    }
    ranges.add((index, index + needle.length));
    start = index + needle.length;
  }
  return ranges;
}
