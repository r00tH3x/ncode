import 'dart:typed_data';

/// Hasil merge tiga arah untuk isi file teks.
class GitTextMergeResult {
  const GitTextMergeResult({
    required this.text,
    required this.conflicted,
    this.conflictCount = 0,
  });

  final String text;
  final bool conflicted;
  final int conflictCount;
}

/// Menggabungkan dua versi teks terhadap basis bersama (diff3 line-based).
///
/// Perubahan yang tidak tumpang tindih digabung otomatis. Bagian yang
/// bertabrakan ditulis dengan penanda konflik Git standar
/// `<<<<<<< localLabel`, `=======`, `>>>>>>> remoteLabel`.
GitTextMergeResult mergeTextThreeWay({
  required String base,
  required String local,
  required String remote,
  String localLabel = 'HEAD',
  String remoteLabel = 'remote',
}) {
  if (local == remote) {
    return GitTextMergeResult(text: local, conflicted: false);
  }
  if (base == local) {
    return GitTextMergeResult(text: remote, conflicted: false);
  }
  if (base == remote) {
    return GitTextMergeResult(text: local, conflicted: false);
  }

  final newline = (local.contains('\r\n') ||
          remote.contains('\r\n') ||
          base.contains('\r\n'))
      ? '\r\n'
      : '\n';
  final baseLines = _splitLines(base);
  final localLines = _splitLines(local);
  final remoteLines = _splitLines(remote);
  final localChanges = _computeChanges(baseLines, localLines);
  final remoteChanges = _computeChanges(baseLines, remoteLines);
  if (localChanges == null || remoteChanges == null) {
    return _wholeFileConflict(
      localLines,
      remoteLines,
      localLabel,
      remoteLabel,
      newline,
    );
  }

  final out = <String>[];
  var pos = 0;
  var i = 0;
  var j = 0;
  var conflicts = 0;

  while (i < localChanges.length || j < remoteChanges.length) {
    final localChange = i < localChanges.length ? localChanges[i] : null;
    final remoteChange = j < remoteChanges.length ? remoteChanges[j] : null;
    if (localChange == null) {
      _appendBase(out, baseLines, pos, remoteChange!.start);
      out.addAll(remoteChange.replacement);
      pos = remoteChange.end;
      j++;
      continue;
    }
    if (remoteChange == null) {
      _appendBase(out, baseLines, pos, localChange.start);
      out.addAll(localChange.replacement);
      pos = localChange.end;
      i++;
      continue;
    }
    if (_sameChange(localChange, remoteChange)) {
      _appendBase(out, baseLines, pos, localChange.start);
      out.addAll(localChange.replacement);
      pos = localChange.end;
      i++;
      j++;
      continue;
    }
    final bothInsertSamePoint = localChange.start == localChange.end &&
        remoteChange.start == remoteChange.end &&
        localChange.start == remoteChange.start;
    if (!bothInsertSamePoint && localChange.end <= remoteChange.start) {
      _appendBase(out, baseLines, pos, localChange.start);
      out.addAll(localChange.replacement);
      pos = localChange.end;
      i++;
      continue;
    }
    if (!bothInsertSamePoint && remoteChange.end <= localChange.start) {
      _appendBase(out, baseLines, pos, remoteChange.start);
      out.addAll(remoteChange.replacement);
      pos = remoteChange.end;
      j++;
      continue;
    }

    // Perubahan bertabrakan: kumpulkan semua perubahan yang tumpang tindih.
    final start = localChange.start < remoteChange.start
        ? localChange.start
        : remoteChange.start;
    var end =
        localChange.end > remoteChange.end ? localChange.end : remoteChange.end;
    final localCluster = <_LineChange>[localChange];
    final remoteCluster = <_LineChange>[remoteChange];
    i++;
    j++;
    while (true) {
      var extended = false;
      if (i < localChanges.length && localChanges[i].start < end) {
        final change = localChanges[i++];
        if (change.end > end) {
          end = change.end;
        }
        localCluster.add(change);
        extended = true;
      }
      if (j < remoteChanges.length && remoteChanges[j].start < end) {
        final change = remoteChanges[j++];
        if (change.end > end) {
          end = change.end;
        }
        remoteCluster.add(change);
        extended = true;
      }
      if (!extended) {
        break;
      }
    }
    _appendBase(out, baseLines, pos, start);
    final localSeg = _applySegment(baseLines, start, end, localCluster);
    final remoteSeg = _applySegment(baseLines, start, end, remoteCluster);
    if (_listEquals(localSeg, remoteSeg)) {
      out.addAll(localSeg);
    } else {
      conflicts++;
      out
        ..add('<<<<<<< ${_singleLine(localLabel)}')
        ..addAll(localSeg)
        ..add('=======')
        ..addAll(remoteSeg)
        ..add('>>>>>>> ${_singleLine(remoteLabel)}');
    }
    pos = end;
  }
  _appendBase(out, baseLines, pos, baseLines.length);
  return GitTextMergeResult(
    text: out.join(newline),
    conflicted: conflicts > 0,
    conflictCount: conflicts,
  );
}

GitTextMergeResult _wholeFileConflict(
  List<String> localLines,
  List<String> remoteLines,
  String localLabel,
  String remoteLabel,
  String newline,
) {
  final out = <String>[
    '<<<<<<< ${_singleLine(localLabel)}',
    ...localLines,
    '=======',
    ...remoteLines,
    '>>>>>>> ${_singleLine(remoteLabel)}',
  ];
  return GitTextMergeResult(
    text: out.join(newline),
    conflicted: true,
    conflictCount: 1,
  );
}

String _singleLine(String value) =>
    value.replaceAll(RegExp(r'[\r\n]+'), ' ').trim();

List<String> _splitLines(String text) {
  final normalized = text.replaceAll('\r\n', '\n');
  return normalized.split('\n');
}

void _appendBase(
  List<String> out,
  List<String> base,
  int from,
  int to,
) {
  if (to > from) {
    out.addAll(base.sublist(from, to));
  }
}

List<String> _applySegment(
  List<String> base,
  int start,
  int end,
  List<_LineChange> changes,
) {
  final out = <String>[];
  var cursor = start;
  for (final change in changes) {
    if (change.start > cursor) {
      out.addAll(base.sublist(cursor, change.start));
    }
    out.addAll(change.replacement);
    cursor = change.end;
  }
  if (end > cursor) {
    out.addAll(base.sublist(cursor, end));
  }
  return out;
}

bool _listEquals(List<String> a, List<String> b) {
  if (a.length != b.length) {
    return false;
  }
  for (var index = 0; index < a.length; index++) {
    if (a[index] != b[index]) {
      return false;
    }
  }
  return true;
}

bool _sameChange(_LineChange a, _LineChange b) {
  return a.start == b.start &&
      a.end == b.end &&
      _listEquals(a.replacement, b.replacement);
}

class _LineChange {
  const _LineChange(this.start, this.end, this.replacement);

  final int start;
  final int end;
  final List<String> replacement;
}

/// Batas sel DP agar file besar tidak membuat UI/isolate kehabisan memori.
const int _maxDiffCells = 1000000;

List<_LineChange>? _computeChanges(List<String> base, List<String> target) {
  final n = base.length;
  final m = target.length;
  if ((n + 1) * (m + 1) > _maxDiffCells) {
    return null;
  }
  final dp = List<Int32List>.generate(
    n + 1,
    (_) => Int32List(m + 1),
  );
  for (var i = n - 1; i >= 0; i--) {
    final row = dp[i];
    final next = dp[i + 1];
    for (var j = m - 1; j >= 0; j--) {
      if (base[i] == target[j]) {
        row[j] = next[j + 1] + 1;
      } else {
        row[j] = next[j] >= row[j + 1] ? next[j] : row[j + 1];
      }
    }
  }
  final changes = <_LineChange>[];
  var i = 0;
  var j = 0;
  while (i < n || j < m) {
    if (i < n && j < m && base[i] == target[j]) {
      i++;
      j++;
      continue;
    }
    final start = i;
    final replacement = <String>[];
    while (i < n || j < m) {
      if (i < n && j < m && base[i] == target[j]) {
        break;
      }
      if (i < n && (j == m || dp[i + 1][j] >= dp[i][j + 1])) {
        i++;
      } else {
        replacement.add(target[j]);
        j++;
      }
    }
    changes.add(_LineChange(start, i, replacement));
  }
  return changes;
}
