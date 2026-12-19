/// Perintah editor yang bekerja pada teks: duplikat baris dan komentar baris.
///
/// Semua fungsi murni (tanpa Flutter) supaya mudah diuji.
library;

import 'editor_nav.dart';
import 'file_utils.dart';

/// Hasil perubahan teks beserta posisi kursor baru.
class TextEdit {
  const TextEdit({
    required this.text,
    required this.selectionStart,
    required this.selectionEnd,
  });

  final String text;
  final int selectionStart;
  final int selectionEnd;
}

/// Awal baris yang memuat [offset].
int lineStartAt(String text, int offset) {
  final limit = offset.clamp(0, text.length);
  if (limit == 0) {
    return 0;
  }
  return text.lastIndexOf('\n', limit - 1) + 1;
}

/// Akhir baris (sebelum newline) yang memuat [offset].
int lineEndAt(String text, int offset) {
  final limit = offset.clamp(0, text.length);
  final next = text.indexOf('\n', limit);
  return next < 0 ? text.length : next;
}

/// Menduplikasi baris tempat kursor berada, lalu menaruh kursor di baris
/// salinannya pada kolom yang sama.
TextEdit duplicateLine(String text, int offset) {
  final start = lineStartAt(text, offset);
  final end = lineEndAt(text, offset);
  final line = text.substring(start, end);
  final column = offset.clamp(start, end) - start;

  final hasNewline = end < text.length;
  final copyStart = hasNewline ? end + 1 : text.length + 1;
  final before = hasNewline ? text.substring(0, end + 1) : '$text\n';
  final after = hasNewline ? text.substring(end + 1) : '';
  final inserted = hasNewline ? '$line\n' : line;

  return TextEdit(
    text: '$before$inserted$after',
    selectionStart: copyStart + column,
    selectionEnd: copyStart + column,
  );
}

/// Daftar offset awal setiap baris logis.
List<int> _lineStarts(String text) {
  final starts = <int>[0];
  for (var i = 0; i < text.length; i++) {
    if (text.codeUnitAt(i) == 0x0A) {
      starts.add(i + 1);
    }
  }
  return starts;
}

/// Indeks baris (0-based) yang memuat [offset].
int _lineIndexAtOffset(List<int> starts, int offset) {
  var line = 0;
  for (var i = 1; i < starts.length && starts[i] <= offset; i++) {
    line = i;
  }
  return line;
}

/// Memindahkan kursor satu baris ke atas/bawah dengan menjaga kolom.
///
/// Kalau baris tujuan lebih pendek, kursor berhenti di akhir baris itu.
int moveCaretVertically(String text, int offset, int delta) {
  final limit = offset.clamp(0, text.length).toInt();
  if (delta == 0) {
    return limit;
  }
  final targetLine = lineOfOffset(text, limit) + delta;
  if (targetLine < 1 || targetLine > lineCount(text)) {
    return limit;
  }
  final column = limit - lineStartAt(text, limit);
  final targetStart = offsetForLine(text, targetLine);
  final targetEnd = lineEndAt(text, targetStart);
  return (targetStart + column).clamp(targetStart, targetEnd).toInt();
}

/// Menyisipkan baris baru di bawah atau di atas baris tempat [offset] berada.
///
/// Indentasi baris saat ini ikut disalin supaya mengetik blok kode tetap rapi.
TextEdit insertLineAt(String text, int offset, {required bool above}) {
  final limit = offset.clamp(0, text.length).toInt();
  final start = lineStartAt(text, limit);
  final end = lineEndAt(text, limit);
  final indent = leadingWhitespace(text.substring(start, end));

  if (above) {
    final insertAt = start;
    final inserted = '$indent\n';
    final caret = insertAt + indent.length;
    return TextEdit(
      text: '${text.substring(0, insertAt)}'
          '$inserted'
          '${text.substring(insertAt)}',
      selectionStart: caret,
      selectionEnd: caret,
    );
  }

  final insertAt = end;
  final inserted = '\n$indent';
  final caret = insertAt + 1 + indent.length;
  return TextEdit(
    text: '${text.substring(0, insertAt)}'
        '$inserted'
        '${text.substring(insertAt)}',
    selectionStart: caret,
    selectionEnd: caret,
  );
}

/// Menghapus baris yang tercakup seleksi.
TextEdit deleteLines(String text, int selectionStart, int selectionEnd) {
  final rawStart = selectionStart.clamp(0, text.length).toInt();
  final rawEnd = selectionEnd.clamp(0, text.length).toInt();
  final start = rawStart <= rawEnd ? rawStart : rawEnd;
  final end = rawStart <= rawEnd ? rawEnd : rawStart;
  if (text.isEmpty) {
    return const TextEdit(text: '', selectionStart: 0, selectionEnd: 0);
  }

  final starts = _lineStarts(text);
  final firstLine = _lineIndexAtOffset(starts, start);
  var lastLine = _lineIndexAtOffset(starts, end);
  if (end > start && lastLine > firstLine && end == starts[lastLine]) {
    lastLine--;
  }

  final lineStart = starts[firstLine];
  var deleteStart = lineStart;
  var deleteEnd =
      lastLine + 1 < starts.length ? starts[lastLine + 1] : text.length;
  if (lastLine == starts.length - 1 && lineStart > 0) {
    // Baris terakhir: ikut hapus newline sebelumnya supaya tidak tersisa
    // baris kosong di ujung dokumen.
    deleteStart = lineStart - 1;
    deleteEnd = text.length;
  }

  final newText =
      '${text.substring(0, deleteStart)}${text.substring(deleteEnd)}';
  return TextEdit(
    text: newText,
    selectionStart: deleteStart,
    selectionEnd: deleteStart,
  );
}

/// Memindahkan baris yang tercakup seleksi satu baris ke atas ([delta] -1)
/// atau ke bawah ([delta] 1).
TextEdit moveLines(
  String text,
  int selectionStart,
  int selectionEnd,
  int delta,
) {
  final rawStart = selectionStart.clamp(0, text.length).toInt();
  final rawEnd = selectionEnd.clamp(0, text.length).toInt();
  final start = rawStart <= rawEnd ? rawStart : rawEnd;
  final end = rawStart <= rawEnd ? rawEnd : rawStart;
  if (text.isEmpty || (delta != -1 && delta != 1)) {
    return TextEdit(
      text: text,
      selectionStart: rawStart,
      selectionEnd: rawEnd,
    );
  }

  final starts = _lineStarts(text);
  final firstLine = _lineIndexAtOffset(starts, start);
  var lastLine = _lineIndexAtOffset(starts, end);
  if (end > start && lastLine > firstLine && end == starts[lastLine]) {
    lastLine--;
  }
  if ((delta < 0 && firstLine == 0) ||
      (delta > 0 && lastLine == starts.length - 1)) {
    return TextEdit(
      text: text,
      selectionStart: rawStart,
      selectionEnd: rawEnd,
    );
  }

  final lines = text.split('\n');
  final block = lines.sublist(firstLine, lastLine + 1);
  lines.removeRange(firstLine, lastLine + 1);
  final target = delta < 0 ? firstLine - 1 : firstLine + 1;
  lines.insertAll(target, block);

  final newText = lines.join('\n');
  final newStarts = _lineStarts(newText);
  final movedFirst = target;
  final movedLast = target + block.length - 1;
  final newBlockStart = newStarts[movedFirst];
  final newBlockEnd = movedLast + 1 < newStarts.length
      ? newStarts[movedLast + 1]
      : newText.length;

  if (start == end) {
    final column = start - starts[firstLine];
    final lineEnd = lineEndAt(newText, newBlockStart);
    final caret =
        (newBlockStart + column).clamp(newBlockStart, lineEnd).toInt();
    return TextEdit(
      text: newText,
      selectionStart: caret,
      selectionEnd: caret,
    );
  }

  final oldBlockStart = starts[firstLine];
  final mappedStart = (newBlockStart + (start - oldBlockStart))
      .clamp(newBlockStart, newBlockEnd)
      .toInt();
  final mappedEnd = (newBlockStart + (end - oldBlockStart))
      .clamp(newBlockStart, newBlockEnd)
      .toInt();
  return TextEdit(
    text: newText,
    selectionStart: mappedStart,
    selectionEnd: mappedEnd,
  );
}

/// Sintaks komentar untuk bahasa tertentu.
///
/// Mengembalikan `null` kalau bahasa belum didukung.
CommentSyntax? commentSyntaxFor(String languageId) {
  switch (languageId) {
    case 'html':
    case 'xml':
    case 'markdown':
      return const CommentSyntax(prefix: '<!-- ', suffix: ' -->');
    case 'python':
    case 'bash':
    case 'yaml':
    case 'ruby':
      return const CommentSyntax(prefix: '# ');
    case 'sql':
      return const CommentSyntax(prefix: '-- ');
    case 'css':
    case 'scss':
    case 'javascript':
    case 'typescript':
    case 'jsx':
    case 'tsx':
    case 'dart':
    case 'java':
    case 'kotlin':
    case 'swift':
    case 'go':
    case 'rust':
    case 'c':
    case 'cpp':
    case 'csharp':
    case 'php':
    case 'json':
      return const CommentSyntax(prefix: '// ');
    default:
      return null;
  }
}

class CommentSyntax {
  const CommentSyntax({required this.prefix, this.suffix = ''});

  final String prefix;
  final String suffix;

  bool get isBlock => suffix.isNotEmpty;
}

/// Menambahkan atau menghapus komentar pada baris yang tercakup seleksi.
///
/// Kalau semua baris berisi sudah berkomentar, komentar dihapus; kalau belum,
/// komentar ditambahkan. Baris kosong tidak diubah.
TextEdit toggleLineComment(
  String text,
  int selectionStart,
  int selectionEnd,
  CommentSyntax syntax,
) {
  final start = lineStartAt(text, selectionStart);
  final rawEnd = lineEndAt(text, selectionEnd);
  final regionEnd = rawEnd > text.length ? text.length : rawEnd;
  final region = text.substring(start, regionEnd);
  final lines = region.split('\n');

  final prefix = syntax.prefix;
  final suffix = syntax.suffix;

  bool isCommented(String line) {
    final trimmed = line.trimLeft();
    if (!trimmed.startsWith(prefix.trimRight())) {
      return false;
    }
    if (suffix.isEmpty) {
      return true;
    }
    return trimmed.trimRight().endsWith(suffix.trim());
  }

  final contentLines = lines.where((line) => line.trim().isNotEmpty).toList();
  if (contentLines.isEmpty) {
    return TextEdit(
      text: text,
      selectionStart: selectionStart,
      selectionEnd: selectionEnd,
    );
  }
  final allCommented = contentLines.every(isCommented);

  final updated = <String>[];
  for (final line in lines) {
    if (line.trim().isEmpty) {
      updated.add(line);
      continue;
    }
    final indentLength = line.length - line.trimLeft().length;
    final indent = line.substring(0, indentLength);
    var body = line.substring(indentLength);
    if (allCommented) {
      if (body.startsWith(prefix)) {
        body = body.substring(prefix.length);
      } else if (body.startsWith(prefix.trimRight())) {
        body = body.substring(prefix.trimRight().length);
        if (body.startsWith(' ')) {
          body = body.substring(1);
        }
      }
      if (suffix.isNotEmpty && body.trimRight().endsWith(suffix.trim())) {
        final cut = body.trimRight();
        body = cut.substring(0, cut.length - suffix.trim().length).trimRight();
      }
      updated.add('$indent$body');
    } else {
      final closing = suffix.isEmpty ? '' : suffix;
      updated.add('$indent$prefix$body$closing');
    }
  }

  final updatedRegion = updated.join('\n');
  final newText = '${text.substring(0, start)}'
      '$updatedRegion'
      '${text.substring(regionEnd)}';

  if (selectionStart == selectionEnd) {
    final relative = text.substring(start, selectionStart);
    final caretLine = '\n'.allMatches(relative).length;
    final caretColumn = selectionStart - lineStartAt(text, selectionStart);
    final line = lines[caretLine.clamp(0, lines.length - 1).toInt()];
    var delta = 0;
    if (line.trim().isNotEmpty) {
      final indentLength = line.length - line.trimLeft().length;
      if (allCommented) {
        if (caretColumn >= indentLength + syntax.prefix.length) {
          delta -= syntax.prefix.length;
        }
        if (syntax.suffix.isNotEmpty && caretColumn >= line.length) {
          delta -= syntax.suffix.length;
        }
      } else if (caretColumn >= indentLength) {
        delta += syntax.prefix.length;
        if (syntax.suffix.isNotEmpty && caretColumn >= line.length) {
          delta += syntax.suffix.length;
        }
      }
    }
    final caret = (selectionStart + delta)
        .clamp(start, start + updatedRegion.length)
        .toInt();
    return TextEdit(
      text: newText,
      selectionStart: caret,
      selectionEnd: caret,
    );
  }

  return TextEdit(
    text: newText,
    selectionStart: start,
    selectionEnd: start + updatedRegion.length,
  );
}
