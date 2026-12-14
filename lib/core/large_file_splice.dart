/// Mengganti satu rentang byte di file besar tanpa memuat seluruh isinya.
///
/// Dipakai oleh "Edit halaman" di penampil file besar: halaman yang sedang
/// terlihat diganti dengan teks baru, sisa file disalin apa adanya.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Ringkasan hasil [spliceLargeFile].
class SpliceSummary {
  const SpliceSummary({required this.bytesWritten});

  final int bytesWritten;
}

/// Mengganti byte pada rentang `[start, end)` dengan [replacement].
///
/// Hasil ditulis ke file sementara di folder yang sama, lalu file asli
/// ditukar. Kalau penukaran gagal, file asli dikembalikan. Melempar
/// [RangeError] kalau rentang di luar isi file.
Future<SpliceSummary> spliceLargeFile(
  String path,
  int start,
  int end,
  String replacement,
) async {
  final original = File(path);
  final length = await original.length();
  if (start < 0 || end < start || end > length) {
    throw RangeError.range(start, 0, length, 'start');
  }

  final replacementBytes = Uint8List.fromList(utf8.encode(replacement));

  final temp = File('$path.ncode-tmp');
  final backup = File('$path.ncode-bak');
  final sink = temp.openWrite();
  final buffer = BytesBuilder(copy: true);
  var bytesWritten = 0;
  var inserted = false;
  var consumed = 0;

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
    await for (final piece in source) {
      var local = 0;
      while (local < piece.length) {
        final absolute = consumed + local;
        if (absolute < start) {
          final take = _min(piece.length - local, start - absolute);
          write(piece.sublist(local, local + take));
          local += take;
        } else if (absolute < end) {
          if (!inserted) {
            write(replacementBytes);
            inserted = true;
          }
          local += _min(piece.length - local, end - absolute);
        } else {
          if (!inserted) {
            write(replacementBytes);
            inserted = true;
          }
          write(piece.sublist(local));
          local = piece.length;
        }
      }
      consumed += piece.length;
    }

    // Penyisipan di akhir file (start == end == length) belum tertulis.
    if (!inserted) {
      write(replacementBytes);
    }
    if (buffer.isNotEmpty) {
      sink.add(buffer.takeBytes());
    }

    await sink.flush();
    await sink.close();

    await _deleteQuietly(backup);
    await original.rename(backup.path);
    try {
      await temp.rename(path);
    } catch (error) {
      try {
        await backup.rename(path);
      } catch (_) {
        // Biarkan error asli yang dilaporkan.
      }
      await _deleteQuietly(temp);
      rethrow;
    }
    await _deleteQuietly(backup);
    return SpliceSummary(bytesWritten: bytesWritten);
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

int _min(int a, int b) => a < b ? a : b;

Future<void> _deleteQuietly(File file) async {
  try {
    if (await file.exists()) {
      await file.delete();
    }
  } catch (_) {
    // File sementara bisa terkunci; jangan gagalkan operasi utama.
  }
}
