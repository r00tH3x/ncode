import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../core/large_file.dart';
import '../core/large_file_replace.dart';
import '../core/large_file_search.dart';

export '../core/large_file_replace.dart';
export '../core/large_file_search.dart';

/// Membaca file besar sepotong-sepotong tanpa memuat seluruh isinya.
///
/// Semua operasi baca diserialkan supaya posisi [RandomAccessFile] tidak
/// bertabrakan saat pengguna menekan tombol halaman dengan cepat.
class LargeFileReader {
  LargeFileReader(this.path);

  final String path;

  RandomAccessFile? _raf;
  int _length = 0;
  Future<void>? _opening;
  Future<void> _queue = Future<void>.value();
  bool _closed = false;

  int get length => _length;

  bool get isOpen => _raf != null;

  Future<void> open() {
    if (_raf != null) {
      return Future<void>.value();
    }
    if (_closed) {
      return Future<void>.error(StateError('File sudah ditutup'));
    }
    return _opening ??= _openNow();
  }

  Future<void> _openNow() async {
    try {
      final raf = await File(path).open();
      _raf = raf;
      _length = await raf.length();
    } finally {
      _opening = null;
    }
  }

  Future<TextChunk> readChunk(
    int offset, {
    int pageSize = FileSizeLimits.viewerPageBytes,
    bool alignToLine = true,
  }) {
    final completer = Completer<TextChunk>();
    _queue = _queue.then((_) async {
      try {
        completer.complete(
          await _readChunk(offset,
              pageSize: pageSize, alignToLine: alignToLine),
        );
      } catch (error, stack) {
        completer.completeError(error, stack);
      }
    });
    return completer.future;
  }

  Future<TextChunk> _readChunk(
    int offset, {
    required int pageSize,
    required bool alignToLine,
  }) async {
    final raf = _raf;
    if (raf == null || _closed) {
      throw StateError('File belum dibuka');
    }
    final start = offset.clamp(0, _length);
    final wanted = math.min(pageSize, _length - start);

    // Halaman hanya dipotong ke awal baris kalau offset memang berada di
    // tengah baris. Offset dari navigasi/pencarian sudah tepat di awal baris.
    var skipPartialFirstLine = false;
    if (start > 0 && alignToLine) {
      await raf.setPosition(start - 1);
      final previous = await raf.read(1);
      skipPartialFirstLine = previous.isEmpty || previous[0] != 0x0A;
    }

    await raf.setPosition(start);
    final bytes = await raf.read(wanted);
    return chunkText(
      bytes,
      start,
      _length,
      skipPartialFirstLine: skipPartialFirstLine,
    );
  }

  Future<void> close() {
    _closed = true;
    final completer = Completer<void>();
    _queue = _queue.then((_) async {
      // Tunggu proses buka yang mungkin masih berjalan supaya file tidak
      // tertinggal terbuka setelah layar ditutup.
      try {
        await _opening;
      } catch (_) {
        // Gagal membuka tidak perlu dilaporkan saat membersihkan.
      }
      final raf = _raf;
      _raf = null;
      try {
        await raf?.close();
      } catch (_) {
        // File bisa sudah tertutup; tidak perlu menggagalkan pembersihan.
      }
      completer.complete();
    });
    return completer.future;
  }
}

/// Mencari [term] di seluruh file besar di isolate terpisah.
Future<LargeFileSearchResult> searchLargeFile(
  String path,
  String term, {
  bool caseSensitive = false,
  int limit = 100,
}) {
  return compute(_searchEntry, <String, Object?>{
    'path': path,
    'term': term,
    'caseSensitive': caseSensitive,
    'limit': limit,
  });
}

/// Mengganti [term] dengan [replacement] di file besar pada isolate terpisah
/// supaya antarmuka tidak membeku.
Future<ReplaceSummary> replaceLargeFile(
  String path,
  String term,
  String replacement, {
  bool caseSensitive = true,
  int? maxReplacements,
}) {
  return compute(_replaceEntry, <String, Object?>{
    'path': path,
    'term': term,
    'replacement': replacement,
    'caseSensitive': caseSensitive,
    'maxReplacements': maxReplacements,
  });
}

Future<ReplaceSummary> _replaceEntry(Map<String, Object?> args) {
  return replaceInLargeFile(
    args['path']! as String,
    args['term']! as String,
    args['replacement']! as String,
    caseSensitive: args['caseSensitive']! as bool,
    maxReplacements: args['maxReplacements'] as int?,
  );
}

LargeFileSearchResult _searchEntry(Map<String, Object?> args) {
  return searchLargeFileSync(
    args['path']! as String,
    args['term']! as String,
    caseSensitive: args['caseSensitive']! as bool,
    limit: args['limit']! as int,
  );
}
