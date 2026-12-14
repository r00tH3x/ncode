/// Perintah editor yang bekerja pada teks: duplikat baris dan komentar baris.
///
/// Semua fungsi murni (tanpa Flutter) supaya mudah diuji.
library;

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
