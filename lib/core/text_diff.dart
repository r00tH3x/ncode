import 'dart:math' as math;

/// Jenis satu baris dalam hasil diff.
enum DiffKind { equal, added, removed }

class DiffLine {
  const DiffLine({
    required this.kind,
    required this.text,
    this.oldLine,
    this.newLine,
  });

  final DiffKind kind;
  final String text;

  /// Nomor baris di versi lama (null untuk baris yang ditambahkan).
  final int? oldLine;

  /// Nomor baris di versi baru (null untuk baris yang dihapus).
  final int? newLine;
}

class DiffStats {
  const DiffStats({required this.added, required this.removed});

  final int added;
  final int removed;

  bool get hasChanges => added > 0 || removed > 0;
}

/// Satu baris yang ditampilkan di UI diff: bisa baris biasa atau penanda
/// bahwa ada sekian baris sama yang disembunyikan.
class DiffRow {
  const DiffRow.line(this.line) : skipped = 0;

  const DiffRow.gap(this.skipped) : line = null;

  final DiffLine? line;
  final int skipped;

  bool get isGap => line == null;
}

/// Membandingkan dua teks per baris dan menghasilkan diff unified.
///
/// Memakai algoritma Myers dengan pemangkasan prefix/suffix, jadi perubahan
/// kecil di file besar tetap cepat. Kalau perbedaannya terlalu ekstrem,
/// hasilnya jatuh ke "semua baris lama dihapus, semua baris baru ditambah".
List<DiffLine> computeLineDiff(String oldText, String newText) {
  final oldLines = _splitLines(oldText);
  final newLines = _splitLines(newText);

  final ops = <_Op>[];
  var start = 0;
  while (start < oldLines.length &&
      start < newLines.length &&
      oldLines[start] == newLines[start]) {
    ops.add(_Op.equal(oldLines[start]));
    start++;
  }

  var endOld = oldLines.length - 1;
  var endNew = newLines.length - 1;
  while (endOld >= start &&
      endNew >= start &&
      oldLines[endOld] == newLines[endNew]) {
    endOld--;
    endNew--;
  }

  final middleOld = oldLines.sublist(start, endOld + 1);
  final middleNew = newLines.sublist(start, endNew + 1);

  if (middleOld.isEmpty) {
    for (final line in middleNew) {
      ops.add(_Op.added(line));
    }
  } else if (middleNew.isEmpty) {
    for (final line in middleOld) {
      ops.add(_Op.removed(line));
    }
  } else if (middleOld.length > 20000 || middleNew.length > 20000) {
    ops.addAll(_replaceAll(middleOld, middleNew));
  } else {
    ops.addAll(_myers(middleOld, middleNew));
  }

  for (var index = endOld + 1; index < oldLines.length; index++) {
    ops.add(_Op.equal(oldLines[index]));
  }

  final result = <DiffLine>[];
  var oldLine = 1;
  var newLine = 1;
  for (final op in ops) {
    switch (op.kind) {
      case DiffKind.equal:
        result.add(
          DiffLine(
            kind: DiffKind.equal,
            text: op.text,
            oldLine: oldLine,
            newLine: newLine,
          ),
        );
        oldLine++;
        newLine++;
      case DiffKind.removed:
        result.add(
          DiffLine(
            kind: DiffKind.removed,
            text: op.text,
            oldLine: oldLine,
          ),
        );
        oldLine++;
      case DiffKind.added:
        result.add(
          DiffLine(
            kind: DiffKind.added,
            text: op.text,
            newLine: newLine,
          ),
        );
        newLine++;
    }
  }

  return result;
}

DiffStats computeDiffStats(List<DiffLine> lines) {
  var added = 0;
  var removed = 0;
  for (final line in lines) {
    if (line.kind == DiffKind.added) {
      added++;
    } else if (line.kind == DiffKind.removed) {
      removed++;
    }
  }
  return DiffStats(added: added, removed: removed);
}

/// Memotong baris sama yang jauh dari perubahan, menyisakan [context] baris
/// di sekitar setiap perubahan.
List<DiffRow> foldDiff(List<DiffLine> lines, {int context = 3}) {
  if (lines.isEmpty) {
    return const <DiffRow>[];
  }

  final keep = List<bool>.filled(lines.length, false);
  var hasChanges = false;
  for (var index = 0; index < lines.length; index++) {
    if (lines[index].kind == DiffKind.equal) {
      continue;
    }
    hasChanges = true;
    final from = math.max(0, index - context);
    final to = math.min(lines.length - 1, index + context);
    for (var cursor = from; cursor <= to; cursor++) {
      keep[cursor] = true;
    }
  }

  if (!hasChanges) {
    return const <DiffRow>[];
  }

  final rows = <DiffRow>[];
  var index = 0;
  while (index < lines.length) {
    if (keep[index]) {
      rows.add(DiffRow.line(lines[index]));
      index++;
      continue;
    }
    var end = index;
    while (end < lines.length && !keep[end]) {
      end++;
    }
    rows.add(DiffRow.gap(end - index));
    index = end;
  }
  return rows;
}

List<_Op> _replaceAll(List<String> oldLines, List<String> newLines) {
  return <_Op>[
    for (final line in oldLines) _Op.removed(line),
    for (final line in newLines) _Op.added(line),
  ];
}

List<_Op> _myers(List<String> oldLines, List<String> newLines) {
  const maxDistance = 1200;
  final n = oldLines.length;
  final m = newLines.length;
  final max = n + m;
  final offset = max + 1;
  final v = List<int>.filled(2 * max + 3, 0);
  final trace = <List<int>>[];
  var finalDistance = -1;

  for (var distance = 0; distance <= max; distance++) {
    if (distance > maxDistance) {
      break;
    }
    trace.add(v.sublist(offset - distance, offset + distance + 1));

    for (var diagonal = -distance; diagonal <= distance; diagonal += 2) {
      final index = offset + diagonal;
      int x;
      if (diagonal == -distance ||
          (diagonal != distance && v[index - 1] < v[index + 1])) {
        x = v[index + 1];
      } else {
        x = v[index - 1] + 1;
      }
      var y = x - diagonal;
      while (x < n && y < m && oldLines[x] == newLines[y]) {
        x++;
        y++;
      }
      v[index] = x;
      if (x >= n && y >= m) {
        finalDistance = distance;
        break;
      }
    }
    if (finalDistance >= 0) {
      break;
    }
  }

  if (finalDistance < 0) {
    return _replaceAll(oldLines, newLines);
  }

  final reversed = <_Op>[];
  var x = n;
  var y = m;

  for (var distance = finalDistance; distance > 0; distance--) {
    final snapshot = trace[distance];
    final diagonal = x - y;
    final int previousDiagonal;
    if (diagonal == -distance ||
        (diagonal != distance &&
            snapshot[diagonal - 1 + distance] <
                snapshot[diagonal + 1 + distance])) {
      previousDiagonal = diagonal + 1;
    } else {
      previousDiagonal = diagonal - 1;
    }

    final previousX = snapshot[previousDiagonal + distance];
    final previousY = previousX - previousDiagonal;

    while (x > previousX && y > previousY) {
      reversed.add(_Op.equal(oldLines[x - 1]));
      x--;
      y--;
    }

    if (x == previousX) {
      reversed.add(_Op.added(newLines[y - 1]));
      y--;
    } else {
      reversed.add(_Op.removed(oldLines[x - 1]));
      x--;
    }
  }

  while (x > 0 && y > 0) {
    reversed.add(_Op.equal(oldLines[x - 1]));
    x--;
    y--;
  }
  while (x > 0) {
    reversed.add(_Op.removed(oldLines[x - 1]));
    x--;
  }
  while (y > 0) {
    reversed.add(_Op.added(newLines[y - 1]));
    y--;
  }

  return reversed.reversed.toList(growable: false);
}

List<String> _splitLines(String text) {
  final normalized = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  if (normalized.isEmpty) {
    return const <String>[];
  }
  return normalized.split('\n');
}

class _Op {
  const _Op(this.kind, this.text);

  const _Op.equal(String text) : this(DiffKind.equal, text);

  const _Op.added(String text) : this(DiffKind.added, text);

  const _Op.removed(String text) : this(DiffKind.removed, text);

  final DiffKind kind;
  final String text;
}
