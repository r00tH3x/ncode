import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Hasil penggantian teks pada satu file.
class ReplaceSummary {
  const ReplaceSummary({
    required this.replacements,
    required this.bytesWritten,
  });

  final int replacements;
  final int bytesWritten;

  bool get changed => replacements > 0;
}

/// Mengganti [term] dengan [replacement] di file besar tanpa memuat seluruh
/// isi file ke memori.
///
/// Pencocokan dilakukan pada level byte, jadi file yang bukan UTF-8 tetap aman:
/// bagian di luar [term] disalin apa adanya. Pencarian tanpa peduli huruf hanya
/// melipat huruf ASCII A–Z.
///
/// Hasil ditulis ke file sementara di folder yang sama, lalu file asli
/// ditukar dengan hati-hati. Kalau penukaran gagal, file asli dikembalikan.
Future<ReplaceSummary> replaceInLargeFile(
  String path,
  String term,
  String replacement, {
  bool caseSensitive = true,
  int? maxReplacements,
  int chunkSize = 1024 * 1024,
}) async {
  if (term.isEmpty) {
    throw ArgumentError.value(term, 'term', 'Kata kunci tidak boleh kosong');
  }
  final termBytes = Uint8List.fromList(utf8.encode(term));
  final replacementBytes = Uint8List.fromList(utf8.encode(replacement));
  var chunk = chunkSize < 4 * 1024 ? 4 * 1024 : chunkSize;
  if (termBytes.length * 2 > chunk) {
    chunk = termBytes.length * 2;
  }

  final original = File(path);
  final temp = File('$path.ncode-tmp');
  final backup = File('$path.ncode-bak');
  var replacements = 0;
  var bytesWritten = 0;
  var stopped = false;

  final sink = temp.openWrite();
  // Kumpulkan hasil dulu supaya file tidak ditulis ribuan kali untuk file yang
  // berisi banyak kecocokan (ini bisa sangat lambat di Android).
  final buffer = BytesBuilder(copy: true);
  void write(List<int> bytes) {
    if (bytes.isEmpty) {
      return;
    }
    buffer.add(bytes);
    bytesWritten += bytes.length;
    if (buffer.length >= 256 * 1024) {
      sink.add(buffer.takeBytes());
    }
  }

  try {
    final source = original.openRead();
    // Byte di akhir potongan yang mungkin bagian dari kecocokan berikutnya.
    var pending = Uint8List(0);

    await for (final piece in source) {
      if (stopped) {
        write(piece);
        continue;
      }

      final data = Uint8List(pending.length + piece.length);
      data.setAll(0, pending);
      data.setAll(pending.length, piece);
      pending = Uint8List(0);

      // Kecocokan harus selesai di dalam `data`; sisanya ditunda.
      final safeEnd = data.length - (termBytes.length - 1);
      var cursor = 0;
      var searchFrom = 0;

      while (true) {
        final index = _indexOfBytes(
          data,
          termBytes,
          searchFrom,
          caseSensitive: caseSensitive,
        );
        if (index < 0 || index >= safeEnd) {
          break;
        }
        if (maxReplacements != null && replacements >= maxReplacements) {
          stopped = true;
          break;
        }
        if (index > cursor) {
          write(Uint8List.sublistView(data, cursor, index));
        }
        write(replacementBytes);
        replacements++;
        cursor = index + termBytes.length;
        searchFrom = cursor;
      }

      if (stopped) {
        if (cursor < data.length) {
          write(Uint8List.sublistView(data, cursor));
        }
        continue;
      }

      final keepFrom = cursor > safeEnd ? cursor : safeEnd;
      if (keepFrom > cursor) {
        write(Uint8List.sublistView(data, cursor, keepFrom));
      }
      if (keepFrom < data.length) {
        pending = Uint8List.sublistView(data, keepFrom);
      }
    }

    if (pending.isNotEmpty) {
      write(pending);
    }
    if (buffer.isNotEmpty) {
      sink.add(buffer.takeBytes());
    }

    await sink.flush();
    await sink.close();

    if (replacements == 0) {
      await _deleteQuietly(temp);
      return const ReplaceSummary(replacements: 0, bytesWritten: 0);
    }

    await _deleteQuietly(backup);
    await original.rename(backup.path);
    try {
      await temp.rename(path);
    } catch (error) {
      // Kembalikan file asli kalau penukaran gagal.
      try {
        await backup.rename(path);
      } catch (_) {
        // Biarkan error asli yang dilaporkan.
      }
      await _deleteQuietly(temp);
      rethrow;
    }
    await _deleteQuietly(backup);
    return ReplaceSummary(
      replacements: replacements,
      bytesWritten: bytesWritten,
    );
  } catch (error) {
    try {
      await sink.close();
    } catch (_) {
      // Abaikan; error asli yang penting.
    }
    await _deleteQuietly(temp);
    rethrow;
  }
}

int _indexOfBytes(
  Uint8List data,
  Uint8List term,
  int from, {
  required bool caseSensitive,
}) {
  final last = data.length - term.length;
  if (last < 0) {
    return -1;
  }
  final start = from < 0 ? 0 : from;
  for (var i = start; i <= last; i++) {
    var matched = true;
    for (var j = 0; j < term.length; j++) {
      var a = data[i + j];
      var b = term[j];
      if (!caseSensitive) {
        a = _asciiLower(a);
        b = _asciiLower(b);
      }
      if (a != b) {
        matched = false;
        break;
      }
    }
    if (matched) {
      return i;
    }
  }
  return -1;
}

int _asciiLower(int value) {
  if (value >= 0x41 && value <= 0x5A) {
    return value + 0x20;
  }
  return value;
}

Future<void> _deleteQuietly(File file) async {
  try {
    if (await file.exists()) {
      await file.delete();
    }
  } catch (_) {
    // File sementara bisa terkunci; jangan gagalkan operasi utama.
  }
}
