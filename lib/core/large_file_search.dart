import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'large_file.dart';

/// Satu kemunculan hasil pencarian di file besar.
class LargeFileMatch {
  const LargeFileMatch({
    required this.offset,
    required this.occurrenceOffset,
    required this.line,
  });

  /// Offset byte awal baris tempat kemunculan berada. Kalau baris itu lebih
  /// panjang dari jendela baca, nilainya adalah awal potongan yang memuat
  /// kemunculan.
  final int offset;

  /// Offset byte tepat di awal kata yang dicari.
  final int occurrenceOffset;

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
  final matches = <LargeFileMatch>[];
  var scanned = 0;
  var limitReached = false;

  try {
    if (term.isEmpty) {
      return const LargeFileSearchResult(
        matches: <LargeFileMatch>[],
        scannedBytes: 0,
        limitReached: false,
      );
    }
    final needle = caseSensitive ? term : term.toLowerCase();
    var offset = 0;
    while (offset < length) {
      final wanted = math.min(_searchChunkBytes, length - offset);
      raf.setPositionSync(offset);
      final bytes = raf.readSync(wanted);
      if (bytes.isEmpty) {
        break;
      }

      final endsFile = offset + bytes.length >= length;
      var end = bytes.length;
      var cutAtNewline = false;
      if (!endsFile) {
        final lastNewline = bytes.lastIndexOf(0x0A);
        if (lastNewline >= 0) {
          end = lastNewline;
          cutAtNewline = true;
        } else {
          // Baris lebih panjang dari jendela baca: jangan buang sisanya.
          final aligned = utf8AlignedEnd(bytes, bytes.length);
          end = aligned > 0 ? aligned : bytes.length;
        }
      }

      final text = utf8.decode(
        Uint8List.sublistView(bytes, 0, end),
        allowMalformed: true,
      );
      scanned = offset + end;

      // Peta awal baris dalam karakter dan byte. Newline selalu 1 byte,
      // jadi urutan baris pada teks dan byte tetap sama.
      final byteLineStarts = <int>[0];
      for (var i = 0; i < end; i++) {
        if (bytes[i] == 0x0A) {
          byteLineStarts.add(i + 1);
        }
      }
      final charLineStarts = <int>[0];
      for (var i = 0; i < text.length; i++) {
        if (text.codeUnitAt(i) == 0x0A) {
          charLineStarts.add(i + 1);
        }
      }

      final haystack = caseSensitive ? text : text.toLowerCase();
      final sameLength = haystack.length == text.length;
      var from = 0;
      // Offset byte dihitung bertahap mengikuti urutan kemunculan supaya file
      // raksasa tanpa newline tidak membuat pencarian kuadratik.
      var prefixChar = 0;
      var prefixByte = 0;
      while (true) {
        final index = haystack.indexOf(needle, from);
        if (index < 0) {
          break;
        }
        final lineIndex = sameLength
            ? _lineIndexFor(charLineStarts, index)
            : _newlineCount(haystack, index);
        final lineStart = charLineStarts[lineIndex];
        final lineEnd = lineIndex + 1 < charLineStarts.length
            ? charLineStarts[lineIndex + 1] - 1
            : text.length;
        // Ambil hanya potongan di sekitar kemunculan, bukan seluruh baris.
        // Pada file minify, satu baris bisa sepanjang puluhan MB.
        final snippetStart = math.max(lineStart, index - 60);
        final snippetEnd = math.max(
          snippetStart,
          math.min(lineEnd, index + needle.length + 100),
        );
        var line = text.substring(snippetStart, snippetEnd).trim();
        if (snippetStart > lineStart) {
          line = '…$line';
        }
        if (snippetEnd < lineEnd) {
          line = '$line…';
        }
        final lineByteStart =
            byteLineStarts[math.min(lineIndex, byteLineStarts.length - 1)];
        var occurrenceByte = lineByteStart;
        if (sameLength && index >= prefixChar) {
          occurrenceByte = prefixByte +
              utf8.encode(text.substring(prefixChar, index)).length;
          prefixChar = index;
          prefixByte = occurrenceByte;
        }
        matches.add(
          LargeFileMatch(
            offset: offset + lineByteStart,
            occurrenceOffset: offset + occurrenceByte,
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
      offset += cutAtNewline ? end + 1 : end;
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

/// Jumlah newline sebelum [index] (dipakai kalau panjang teks berubah karena
/// lower-case Unicode).
int _newlineCount(String text, int index) {
  var count = 0;
  for (var i = 0; i < index && i < text.length; i++) {
    if (text.codeUnitAt(i) == 0x0A) {
      count++;
    }
  }
  return count;
}

/// Indeks baris terakhir yang awalnya <= [charIndex].
int _lineIndexFor(List<int> starts, int charIndex) {
  var low = 0;
  var high = starts.length - 1;
  while (low < high) {
    final mid = (low + high + 1) ~/ 2;
    if (starts[mid] <= charIndex) {
      low = mid;
    } else {
      high = mid - 1;
    }
  }
  return low;
}
