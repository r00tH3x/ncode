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
    required this.alignedEnd,
  });

  /// Offset byte baris pertama pada potongan ini.
  final int start;

  /// Offset byte untuk potongan berikutnya.
  final int next;

  /// Teks yang siap ditampilkan.
  final String text;

  /// True kalau ada baris yang dipotong karena halaman habis.
  final bool truncated;

  /// True kalau [next] berada tepat di awal baris (atau akhir file), sehingga
  /// halaman berikutnya tidak perlu membuang sisa baris.
  final bool alignedEnd;

  bool get isEmpty => text.isEmpty;
}

/// Menggeser [end] mundur ke batas karakter UTF-8 supaya karakter multibyte
/// tidak terbelah di antara dua halaman.
int utf8AlignedEnd(Uint8List bytes, int end) {
  if (end <= 0 || bytes.isEmpty) {
    return 0;
  }
  if (end > bytes.length) {
    end = bytes.length;
  }
  var index = end - 1;
  var walked = 0;
  while (index >= 0 && walked < 3 && (bytes[index] & 0xC0) == 0x80) {
    index--;
    walked++;
  }
  if (index < 0) {
    return end;
  }
  final first = bytes[index];
  final expected = first < 0x80
      ? 1
      : (first & 0xE0) == 0xC0
          ? 2
          : (first & 0xF0) == 0xE0
              ? 3
              : (first & 0xF8) == 0xF0
                  ? 4
                  : 1;
  if (index + expected <= end) {
    return end;
  }
  return index;
}

/// Memotong [bytes] (mulai dari [offset]) menjadi potongan selaras baris.
///
/// Halaman selalu dimulai tepat setelah newline sebelumnya, supaya baris tidak
/// tampil setengah. Kalau halaman belum mencapai akhir file, bagian setelah
/// newline terakhir juga dipotong dan akan muncul di halaman berikutnya.
TextChunk chunkText(
  Uint8List bytes,
  int offset,
  int fileLength, {
  bool skipPartialFirstLine = false,
}) {
  if (bytes.isEmpty) {
    return TextChunk(
      start: offset,
      next: offset,
      text: '',
      truncated: false,
      alignedEnd: true,
    );
  }

  var begin = 0;
  if (offset > 0 && skipPartialFirstLine) {
    final newline = bytes.indexOf(0x0A); // '\n'
    if (newline < 0) {
      // Satu baris lebih panjang dari halaman: tampilkan apa adanya dan
      // lanjutkan tepat setelah byte terakhir, jangan buang sisanya.
      final aligned = utf8AlignedEnd(bytes, bytes.length);
      final end = aligned > 0 ? aligned : bytes.length;
      return TextChunk(
        start: offset,
        next: offset + end,
        text: utf8.decode(
          Uint8List.sublistView(bytes, 0, end),
          allowMalformed: true,
        ),
        truncated: true,
        alignedEnd: false,
      );
    }
    begin = newline + 1;
  }

  final reachedEnd = offset + bytes.length >= fileLength;

  var end = bytes.length;
  var next = offset + bytes.length;
  var truncated = false;
  var alignedEnd = true;
  if (!reachedEnd) {
    final lastNewline = bytes.lastIndexOf(0x0A);
    if (lastNewline >= begin) {
      end = lastNewline;
      next = offset + lastNewline + 1;
    } else {
      // Tidak ada newline setelah titik mulai: baris ini lebih panjang dari
      // halaman. Jangan potong ke awal baris berikutnya karena sisa baris
      // panjang akan hilang; lanjutkan di tengah baris.
      final aligned = utf8AlignedEnd(bytes, bytes.length);
      end = aligned > begin ? aligned : bytes.length;
      next = offset + end;
      alignedEnd = false;
    }
    truncated = true;
  }

  final slice = Uint8List.sublistView(bytes, begin, end);
  return TextChunk(
    start: offset + begin,
    next: next,
    text: utf8.decode(slice, allowMalformed: true),
    truncated: truncated,
    alignedEnd: alignedEnd,
  );
}

/// True kalau ada satu baris lebih panjang dari [limit] karakter. Baris
/// sepanjang ini membuat editor berat walau ukuran file masih di bawah batas.
bool hasLineLongerThan(String text, int limit) {
  var run = 0;
  for (var i = 0; i < text.length; i++) {
    if (text.codeUnitAt(i) == 0x0A) {
      run = 0;
    } else {
      run++;
      if (run > limit) {
        return true;
      }
    }
  }
  return false;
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
    // Panjang hasil lower-case bisa berbeda dari teks asli pada beberapa
    // karakter Unicode; jangan sampai melewati panjang baris.
    final end = (index + needle.length).clamp(index, line.length);
    if (index < end) {
      ranges.add((index, end));
    }
    start = index + needle.length;
    if (needle.isEmpty) {
      break;
    }
  }
  return ranges;
}

/// Apakah file sebaiknya dibuka dalam mode ringan (tanpa syntax highlight)?
///
/// Ukuran file saja tidak cukup: file Python/JavaScript beberapa ribu baris
/// masih di bawah 1 MB, tetapi parsing highlight bisa memakan beberapa detik
/// di HP dan membuat aplikasi terasa membeku. Helper ini memakai anggaran
/// baris dan panjang baris supaya file berat langsung terbuka mulus.
bool shouldUseLightEditor({
  required int size,
  required String text,
  required String languageId,
}) {
  if (size >= FileSizeLimits.lightEditorBytes) {
    return true;
  }
  if (languageId == 'plaintext') {
    return false;
  }
  if (languageId == 'markdown') {
    // Markdown jauh lebih ringan, tetapi file raksasa tetap dibatasi.
    if (size > 256 * 1024) {
      return true;
    }
    return exceedsLineBudget(text, maxLines: 5000, maxLineLength: 20000);
  }
  if (size > 48 * 1024) {
    return true;
  }
  return exceedsLineBudget(text, maxLines: 1000, maxLineLength: 4000);
}

/// True kalau [text] punya lebih dari [maxLines] baris atau satu baris lebih
/// panjang dari [maxLineLength]. Satu lintasan tanpa membuat daftar baris.
bool exceedsLineBudget(
  String text, {
  required int maxLines,
  required int maxLineLength,
}) {
  var lines = 1;
  var run = 0;
  for (var i = 0; i < text.length; i++) {
    if (text.codeUnitAt(i) == 0x0A) {
      lines++;
      if (lines > maxLines) {
        return true;
      }
      run = 0;
    } else {
      run++;
      if (run > maxLineLength) {
        return true;
      }
    }
  }
  return false;
}
