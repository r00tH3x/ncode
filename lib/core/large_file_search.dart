import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

/// Satu kemunculan hasil pencarian di file besar.
class LargeFileMatch {
  const LargeFileMatch({required this.offset, required this.line});

  /// Offset byte awal baris tempat kemunculan berada.
  final int offset;

  /// Potongan baris (dipendekkan) untuk ditampilkan.
  final String line;
}

/// Hasil pencarian di file besar.
class LargeFileSearchResult {
  const LargeFileSearchResult({
    required this.matches,
    required this.scannedBytes,
    required this.limitReached,
  });

  final List<LargeFileMatch> matches;
  final int scannedBytes;
  final bool limitReached;
}

const int _searchChunkBytes = 1024 * 1024;

/// Mencari [term] di seluruh file besar tanpa memuat semuanya ke memori.
LargeFileSearchResult searchLargeFileSync(
  String path,
  String term, {
  bool caseSensitive = false,
  int limit = 100,
}) {
  final file = File(path);
  final raf = file.openSync();
  final length = raf.lengthSync();
  final needle = caseSensitive ? term : term.toLowerCase();
  final matches = <LargeFileMatch>[];
  var scanned = 0;
  var limitReached = false;

  try {
    var offset = 0;
    while (offset < length) {
      final wanted = math.min(_searchChunkBytes, length - offset) + 4;
      raf.setPositionSync(offset);
      final bytes = raf.readSync(wanted);
      if (bytes.isEmpty) {
        break;
      }

      var begin = 0;
      if (offset > 0) {
        final newline = bytes.indexOf(0x0A);
        if (newline >= 0) {
          begin = newline + 1;
        }
      }

      final chunkStart = offset + begin;
      final endsFile = chunkStart + (bytes.length - begin) >= length;
      var end = bytes.length;
      if (!endsFile) {
        final lastNewline = bytes.lastIndexOf(0x0A);
        if (lastNewline >= begin) {
          end = lastNewline;
        }
      }

      final text = utf8.decode(
        Uint8List.sublistView(bytes, begin, end),
        allowMalformed: true,
      );
      scanned = chunkStart + (end - begin);
      final haystack = caseSensitive ? text : text.toLowerCase();

      var from = 0;
      while (true) {
        final index = haystack.indexOf(needle, from);
        if (index < 0) {
          break;
        }
        final lineStart = text.lastIndexOf('\n', index) + 1;
        var lineEnd = text.indexOf('\n', index);
        if (lineEnd < 0) {
          lineEnd = text.length;
        }
        var line = text.substring(lineStart, lineEnd).trim();
        if (line.length > 160) {
          final cut = math.max(0, index - lineStart - 40);
          line = '…${line.substring(cut, math.min(line.length, cut + 160))}…';
        }
        matches.add(
          LargeFileMatch(
            offset:
                chunkStart + utf8.encode(text.substring(0, lineStart)).length,
            line: line,
          ),
        );
        if (matches.length >= limit) {
          limitReached = true;
          break;
        }
        from = index + needle.length;
      }

      if (limitReached) {
        break;
      }
      offset = endsFile ? length : chunkStart + (end - begin) + 1;
    }
  } finally {
    raf.closeSync();
  }

  return LargeFileSearchResult(
    matches: matches,
    scannedBytes: scanned,
    limitReached: limitReached,
  );
}
