import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../core/large_file.dart';
import '../core/large_file_search.dart';

export '../core/large_file_search.dart';

/// Membaca file besar sepotong-sepotong tanpa memuat seluruh isinya.
class LargeFileReader {
  LargeFileReader(this.path);

  final String path;

  RandomAccessFile? _raf;
  int _length = 0;

  int get length => _length;

  bool get isOpen => _raf != null;

  Future<void> open() async {
    if (_raf != null) {
      return;
    }
    final raf = await File(path).open();
    _raf = raf;
    _length = await raf.length();
  }

  Future<TextChunk> readChunk(
    int offset, {
    int pageSize = FileSizeLimits.viewerPageBytes,
  }) async {
    final raf = _raf;
    if (raf == null) {
      throw StateError('File belum dibuka');
    }
    final start = offset.clamp(0, _length);
    final wanted = math.min(pageSize, _length - start);
    await raf.setPosition(start);
    final bytes = await raf.read(wanted);
    return chunkText(bytes, start, _length);
  }

  Future<void> close() async {
    final raf = _raf;
    _raf = null;
    await raf?.close();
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

LargeFileSearchResult _searchEntry(Map<String, Object?> args) {
  return searchLargeFileSync(
    args['path']! as String,
    args['term']! as String,
    caseSensitive: args['caseSensitive']! as bool,
    limit: args['limit']! as int,
  );
}
