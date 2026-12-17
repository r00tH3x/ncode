import 'dart:convert';
import 'dart:math' as math;

/// Hasil dari proses "rapikan dokumen".
class FormatResult {
  const FormatResult._({this.text, this.error});

  factory FormatResult.success(String text) => FormatResult._(text: text);

  factory FormatResult.failure(String error) => FormatResult._(error: error);

  final String? text;
  final String? error;

  bool get ok => text != null;
}

/// Bahasa yang punya formatter lokal.
const Set<String> kFormattableLanguages = <String>{
  'html',
  'css',
  'scss',
  'json',
  'js',
  'jsx',
  'ts',
  'tsx',
};

bool supportsFormatting(String languageId) =>
    kFormattableLanguages.contains(languageId);

/// Merapikan dokumen tanpa internet dan tanpa mengubah arti kode.
///
/// Formatter sengaja konservatif: HTML tidak mengubah isi `<pre>`, `<script>`,
/// dan `<style>` (kecuali CSS di dalam `<style>` dirapikan), sedangkan CSS
/// hanya menata indentasi tanpa menghapus komentar atau deklarasi.
FormatResult formatDocument({
  required String languageId,
  required String text,
}) {
  switch (languageId) {
    case 'json':
      return _formatJson(text);
    case 'html':
      return _formatMarkup(text);
    case 'css':
    case 'scss':
      return _formatCss(text);
    case 'js':
    case 'jsx':
    case 'ts':
    case 'tsx':
      return _formatJavaScript(text);
    default:
      return FormatResult.failure(
        'Formatter belum tersedia untuk bahasa ini.',
      );
  }
}

// ---------------------------------------------------------------------------
// JSON
// ---------------------------------------------------------------------------

FormatResult _formatJson(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) {
    return FormatResult.success('');
  }

  try {
    final decoded = jsonDecode(trimmed);
    return FormatResult.success(
      const JsonEncoder.withIndent('  ').convert(decoded),
    );
  } on FormatException catch (error) {
    final message = error.message.trim();
    return FormatResult.failure(
      message.isEmpty ? 'JSON tidak valid.' : 'JSON tidak valid: $message',
    );
  }
}

// ---------------------------------------------------------------------------
// CSS / SCSS
// ---------------------------------------------------------------------------

/// Memecah CSS satu baris menjadi beberapa baris tanpa menyentuh isi string,
/// komentar, `url(...)`, atau interpolasi SCSS `#{...}`.
String _expandCss(String text) {
  final out = StringBuffer();
  var last = '';
  var quote = '';
  var inComment = false;
  var parentheses = 0;
  var interpolation = 0;

  void put(String value) {
    if (value.isEmpty) {
      return;
    }
    out.write(value);
    last = value[value.length - 1];
  }

  for (var index = 0; index < text.length; index++) {
    final char = text[index];

    if (inComment) {
      put(char);
      if (char == '*' && index + 1 < text.length && text[index + 1] == '/') {
        put('/');
        index++;
        inComment = false;
      }
      continue;
    }

    if (quote.isNotEmpty) {
      put(char);
      if (char == r'\' && index + 1 < text.length) {
        put(text[index + 1]);
        index++;
      } else if (char == quote) {
        quote = '';
      }
      continue;
    }

    if (char == '/' && index + 1 < text.length && text[index + 1] == '*') {
      put('/*');
      index++;
      inComment = true;
      continue;
    }

    if (char == '"' || char == "'") {
      put(char);
      quote = char;
      continue;
    }

    if (char == '#' && index + 1 < text.length && text[index + 1] == '{') {
      put('#{');
      index++;
      interpolation++;
      continue;
    }

    if (interpolation > 0) {
      put(char);
      if (char == '{') {
        interpolation++;
      } else if (char == '}') {
        interpolation--;
      }
      continue;
    }

    if (char == '(') {
      put(char);
      parentheses++;
      continue;
    }
    if (char == ')') {
      put(char);
      if (parentheses > 0) {
        parentheses--;
      }
      continue;
    }

    final atEnd = index + 1 >= text.length;
    final next = atEnd ? '\n' : text[index + 1];

    if (char == '{' && parentheses == 0 && last.isNotEmpty && last != '\n') {
      if (last != ' ' && last != '\t') {
        put(' ');
      }
    }

    if (char == '}' && parentheses == 0 && last.isNotEmpty && last != '\n') {
      put('\n');
    }

    put(char);

    if ((char == '{' || char == '}') && next != '\n') {
      put('\n');
    } else if (char == ';' && parentheses == 0 && next != '\n') {
      put('\n');
    }
  }

  final lines = out.toString().split('\n');
  final cleaned = <String>[];
  for (var index = 0; index < lines.length; index++) {
    if (lines[index].trim().isEmpty) {
      var next = index + 1;
      while (next < lines.length && lines[next].trim().isEmpty) {
        next++;
      }
      if (next < lines.length && lines[next].trimLeft().startsWith('}')) {
        continue;
      }
    }
    cleaned.add(lines[index]);
  }

  return cleaned.join('\n');
}

FormatResult _formatCss(String text) {
  final normalized = _expandCss(_normalizeNewlines(text));
  if (normalized.trim().isEmpty) {
    return FormatResult.success('');
  }

  final lines = normalized.split('\n');
  final output = <String>[];
  var depth = 0;
  var inComment = false;

  for (final raw in lines) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      if (output.isNotEmpty && output.last.isNotEmpty) {
        output.add('');
      }
      continue;
    }

    var leadingClosers = 0;
    if (!inComment) {
      while (
          leadingClosers < trimmed.length && trimmed[leadingClosers] == '}') {
        leadingClosers++;
      }
      depth = math.max(0, depth - leadingClosers);
    }

    output.add('${'  ' * depth}$trimmed');

    final scan = _scanCssBraces(trimmed, leadingClosers, inComment);
    depth = math.max(0, depth + scan.delta);
    inComment = scan.inComment;
  }

  while (output.isNotEmpty && output.last.isEmpty) {
    output.removeLast();
  }
  return FormatResult.success(output.join('\n'));
}

({int delta, bool inComment}) _scanCssBraces(
  String line,
  int start,
  bool inComment,
) {
  var delta = 0;
  var comment = inComment;
  var quote = '';

  for (var i = start; i < line.length; i++) {
    final char = line[i];

    if (comment) {
      if (char == '*' && i + 1 < line.length && line[i + 1] == '/') {
        comment = false;
        i++;
      }
      continue;
    }

    if (quote.isNotEmpty) {
      if (char == r'\' && i + 1 < line.length) {
        i++;
      } else if (char == quote) {
        quote = '';
      }
      continue;
    }

    if (char == '/' && i + 1 < line.length && line[i + 1] == '*') {
      comment = true;
      i++;
    } else if (char == '"' || char == "'") {
      quote = char;
    } else if (char == '{') {
      delta++;
    } else if (char == '}') {
      delta--;
    }
  }

  return (delta: delta, inComment: comment);
}

// ---------------------------------------------------------------------------
// JavaScript / TypeScript
// ---------------------------------------------------------------------------

const Set<String> _jsRegexKeywords = <String>{
  'return',
  'typeof',
  'instanceof',
  'in',
  'of',
  'new',
  'delete',
  'void',
  'throw',
  'case',
  'do',
  'else',
  'yield',
  'await',
};

FormatResult _formatJavaScript(String text) {
  final normalized = _normalizeNewlines(text);
  if (normalized.trim().isEmpty) {
    return FormatResult.success('');
  }

  final out = StringBuffer();
  var indent = 0;
  var parenDepth = 0;
  var atLineStart = true;
  var pendingSpace = false;
  var lastChar = '';
  var previous = '';

  void writeToken(String value) {
    if (value.isEmpty) {
      return;
    }
    if (atLineStart) {
      out.write('  ' * indent);
      atLineStart = false;
      pendingSpace = false;
    } else if (pendingSpace) {
      out.write(' ');
    }
    pendingSpace = false;
    out.write(value);
    lastChar = value[value.length - 1];
    if (lastChar == '\n') {
      atLineStart = true;
    }
  }

  /// Menulis string/komentar/template apa adanya tanpa mengubah isinya.
  void writeBlob(String value) {
    if (value.isEmpty) {
      return;
    }
    if (atLineStart) {
      out.write('  ' * indent);
      atLineStart = false;
      pendingSpace = false;
    } else if (pendingSpace) {
      out.write(' ');
    }
    pendingSpace = false;
    out.write(value);
    lastChar = value[value.length - 1];
    if (lastChar == '\n') {
      atLineStart = true;
    }
  }

  void requestSpace() {
    if (!atLineStart) {
      pendingSpace = true;
    }
  }

  void breakLine() {
    pendingSpace = false;
    if (!atLineStart) {
      out.write('\n');
      atLineStart = true;
    }
  }

  var i = 0;
  while (i < normalized.length) {
    final char = normalized[i];

    if (char == '\n') {
      breakLine();
      i++;
      continue;
    }

    if (char == ' ' || char == '\t' || char == '\r') {
      i++;
      requestSpace();
      continue;
    }

    if (char == '/' && i + 1 < normalized.length) {
      final next = normalized[i + 1];
      if (next == '/') {
        final end = normalized.indexOf('\n', i);
        final stop = end < 0 ? normalized.length : end;
        writeBlob(normalized.substring(i, stop));
        i = stop;
        continue;
      }
      if (next == '*') {
        final close = normalized.indexOf('*/', i + 2);
        final stop = close < 0 ? normalized.length : close + 2;
        writeBlob(normalized.substring(i, stop));
        i = stop;
        continue;
      }
    }

    if (char == '"' || char == "'") {
      final end = _scanJsString(normalized, i);
      writeBlob(normalized.substring(i, end));
      i = end;
      previous = 'value';
      continue;
    }

    if (char == '`') {
      final end = _scanJsTemplate(normalized, i);
      writeBlob(normalized.substring(i, end));
      i = end;
      previous = 'value';
      continue;
    }

    if (char == '/' && previous != 'value') {
      final end = _scanJsRegex(normalized, i);
      if (end > i) {
        writeBlob(normalized.substring(i, end));
        i = end;
        previous = 'value';
        continue;
      }
    }

    if (char == '<' && _isJsxAllowedAt(normalized, i)) {
      final jsxEnd = _scanJsxElement(normalized, i);
      if (jsxEnd > i) {
        final raw = normalized.substring(i, jsxEnd);
        final baseIndent = indent + (atLineStart ? 0 : 1);
        writeBlob(_formatJsxElement(raw, baseIndent: baseIndent));
        i = jsxEnd;
        previous = 'value';
        continue;
      }
    }

    if (_isJsWordStart(char)) {
      var end = i + 1;
      while (end < normalized.length && _isJsWordPart(normalized[end])) {
        end++;
      }
      final word = normalized.substring(i, end);
      writeToken(word);
      previous = _jsRegexKeywords.contains(word) ? 'operator' : 'value';
      i = end;
      continue;
    }

    if (_isDigit(char)) {
      var end = i + 1;
      while (end < normalized.length && _isJsNumberPart(normalized[end])) {
        end++;
      }
      writeToken(normalized.substring(i, end));
      previous = 'value';
      i = end;
      continue;
    }

    switch (char) {
      case '{':
        var nextIndex = i + 1;
        while (
            nextIndex < normalized.length && _isSpace(normalized[nextIndex])) {
          nextIndex++;
        }
        final empty =
            nextIndex < normalized.length && normalized[nextIndex] == '}';
        if (_needsSpaceBeforeBrace(lastChar)) {
          requestSpace();
        }
        if (empty) {
          writeToken('{}');
          previous = 'value';
          i = nextIndex + 1;
          var after = i;
          while (after < normalized.length && _isSpace(normalized[after])) {
            after++;
          }
          final afterChar = after < normalized.length ? normalized[after] : '';
          if (_isJsWordStart(afterChar)) {
            var end = after + 1;
            while (end < normalized.length && _isJsWordPart(normalized[end])) {
              end++;
            }
            final word = normalized.substring(after, end);
            if (word == 'else' ||
                word == 'catch' ||
                word == 'finally' ||
                word == 'while') {
              requestSpace();
            } else {
              breakLine();
            }
          } else if (afterChar == ';' ||
              afterChar == ',' ||
              afterChar == ')' ||
              afterChar == ']' ||
              afterChar == '.' ||
              afterChar == '(' ||
              afterChar == ':') {
            // Tetap menempel: `{};`, `{},`, `{}()`.
          } else {
            requestSpace();
          }
          continue;
        }
        writeToken('{');
        indent++;
        breakLine();
        previous = 'operator';
        i++;
        continue;

      case '}':
        breakLine();
        if (indent > 0) {
          indent--;
        }
        writeToken('}');
        i++;
        previous = 'value';
        var nextIndex = i;
        while (
            nextIndex < normalized.length && _isSpace(normalized[nextIndex])) {
          nextIndex++;
        }
        final nextChar =
            nextIndex < normalized.length ? normalized[nextIndex] : '';
        if (_staysAfterClosingBrace(nextChar)) {
          // `};`, `},`, `})`, `].` tetap menempel.
        } else if (_isJsWordStart(nextChar)) {
          var end = nextIndex + 1;
          while (end < normalized.length && _isJsWordPart(normalized[end])) {
            end++;
          }
          final word = normalized.substring(nextIndex, end);
          if (word == 'else' ||
              word == 'catch' ||
              word == 'finally' ||
              word == 'while') {
            requestSpace();
          } else {
            breakLine();
          }
        } else {
          breakLine();
        }
        continue;

      case ';':
        writeToken(';');
        i++;
        if (parenDepth == 0) {
          breakLine();
        } else {
          var after = i;
          while (after < normalized.length && _isSpace(normalized[after])) {
            after++;
          }
          final afterChar = after < normalized.length ? normalized[after] : '';
          if (afterChar != ';' && afterChar != ')') {
            requestSpace();
          }
        }
        previous = 'operator';
        continue;

      case '(':
        writeToken('(');
        parenDepth++;
        previous = 'operator';
        i++;
        continue;

      case ')':
        pendingSpace = false;
        writeToken(')');
        if (parenDepth > 0) {
          parenDepth--;
        }
        previous = 'value';
        i++;
        continue;

      case '[':
        writeToken('[');
        previous = 'operator';
        i++;
        continue;

      case ']':
        pendingSpace = false;
        writeToken(']');
        previous = 'value';
        i++;
        continue;

      case ',':
        writeToken(',');
        requestSpace();
        previous = 'operator';
        i++;
        continue;

      case ':':
        writeToken(':');
        requestSpace();
        previous = 'operator';
        i++;
        continue;

      case '?':
        if (normalized.startsWith('??=', i)) {
          requestSpace();
          writeToken('??=');
          requestSpace();
          i += 3;
        } else if (normalized.startsWith('??', i)) {
          requestSpace();
          writeToken('??');
          requestSpace();
          i += 2;
        } else if (normalized.startsWith('?.', i)) {
          writeToken('?.');
          i += 2;
        } else {
          writeToken('?');
          requestSpace();
          i++;
        }
        previous = 'operator';
        continue;
    }

    final operator = _jsOperatorAt(normalized, i);
    if (operator != null) {
      final spaced = _jsSpacedOperators.contains(operator);
      if (spaced) {
        requestSpace();
      }
      writeToken(operator);
      if (spaced) {
        requestSpace();
      }
      previous = (operator == '++' || operator == '--') ? 'value' : 'operator';
      i += operator.length;
      continue;
    }

    writeToken(char);
    previous = 'operator';
    i++;
  }

  return FormatResult.success(out.toString().trimRight());
}

bool _needsSpaceBeforeBrace(String lastChar) {
  if (lastChar.isEmpty) {
    return false;
  }
  if (lastChar == '>') {
    return true;
  }
  if (lastChar == ')' ||
      lastChar == ']' ||
      lastChar == '}' ||
      lastChar == '"' ||
      lastChar == "'" ||
      lastChar == '`') {
    return true;
  }
  return _isJsWordPart(lastChar);
}

bool _staysAfterClosingBrace(String nextChar) {
  return nextChar == ';' ||
      nextChar == ',' ||
      nextChar == ')' ||
      nextChar == ']' ||
      nextChar == '.' ||
      nextChar == '(' ||
      nextChar == ':';
}

const Set<String> _jsSpacedOperators = <String>{
  '=',
  '+=',
  '-=',
  '*=',
  '/=',
  '%=',
  '&=',
  '|=',
  '^=',
  '**=',
  '&&=',
  '||=',
  '??=',
  '=>',
};

const List<String> _jsOperators = <String>[
  '>>>=',
  '===',
  '!==',
  '**=',
  '&&=',
  '||=',
  '??=',
  '>>>',
  '<<=',
  '>>=',
  '==',
  '!=',
  '<=',
  '>=',
  '=>',
  '+=',
  '-=',
  '*=',
  '/=',
  '%=',
  '&=',
  '|=',
  '^=',
  '++',
  '--',
  '&&',
  '||',
  '??',
  '?.',
  '**',
];

/// Operator terpanjang yang cocok di posisi [index], atau `null`.
String? _jsOperatorAt(String text, int index) {
  for (final operator in _jsOperators) {
    if (text.startsWith(operator, index)) {
      return operator;
    }
  }
  const singles = '=+-*/%<>!&|^~';
  final char = text[index];
  if (singles.contains(char)) {
    return char;
  }
  return null;
}

bool _isJsWordStart(String char) {
  if (char.isEmpty) {
    return false;
  }
  final code = char.codeUnitAt(0);
  return (code >= 65 && code <= 90) ||
      (code >= 97 && code <= 122) ||
      char == '_' ||
      char == r'$';
}

bool _isJsWordPart(String char) {
  if (_isJsWordStart(char)) {
    return true;
  }
  return _isDigit(char);
}

bool _isDigit(String char) {
  if (char.isEmpty) {
    return false;
  }
  final code = char.codeUnitAt(0);
  return code >= 48 && code <= 57;
}

bool _isJsNumberPart(String char) {
  return _isJsWordPart(char) || char == '.' || char == '#';
}

bool _isSpace(String char) {
  return char == ' ' || char == '\t' || char == '\r' || char == '\n';
}

/// Mengembalikan indeks setelah string, atau posisi newline kalau tidak
/// ditutup (supaya sisa file tidak ikut ditelan).
int _scanJsString(String text, int start) {
  final quote = text[start];
  var i = start + 1;
  while (i < text.length) {
    final char = text[i];
    if (char == r'\') {
      i += 2;
      continue;
    }
    if (char == '\n') {
      return i;
    }
    if (char == quote) {
      return i + 1;
    }
    i++;
  }
  return text.length;
}

/// Memindai template literal termasuk `${...}` bersarang. Isinya tidak
/// diubah, jadi kalau pemindaian salah pun kode tetap utuh.
int _scanJsTemplate(String text, int start) {
  var i = start + 1;
  var expressionDepth = 0;
  while (i < text.length) {
    final char = text[i];
    if (char == r'\') {
      i += 2;
      continue;
    }
    if (expressionDepth == 0) {
      if (char == '`') {
        return i + 1;
      }
      if (char == r'$' && i + 1 < text.length && text[i + 1] == '{') {
        expressionDepth = 1;
        i += 2;
        continue;
      }
      i++;
      continue;
    }

    if (char == '{') {
      expressionDepth++;
    } else if (char == '}') {
      expressionDepth--;
    } else if (char == '"' || char == "'") {
      i = _scanJsString(text, i);
      continue;
    } else if (char == '`') {
      i = _scanJsTemplate(text, i);
      continue;
    } else if (char == '/' && i + 1 < text.length) {
      if (text[i + 1] == '/') {
        final newline = text.indexOf('\n', i);
        i = newline < 0 ? text.length : newline;
        continue;
      }
      if (text[i + 1] == '*') {
        final close = text.indexOf('*/', i + 2);
        i = close < 0 ? text.length : close + 2;
        continue;
      }
    }
    i++;
  }
  return text.length;
}

/// Memindai regex literal. Mengembalikan [start] kalau bukan regex yang valid
/// (misalnya operator pembagian biasa).
int _scanJsRegex(String text, int start) {
  var i = start + 1;
  var inClass = false;
  var hasContent = false;
  while (i < text.length) {
    final char = text[i];
    if (char == '\n') {
      return start;
    }
    if (char == r'\') {
      hasContent = true;
      i += 2;
      continue;
    }
    if (char == '[') {
      inClass = true;
    } else if (char == ']') {
      inClass = false;
    } else if (char == '/' && !inClass) {
      if (!hasContent) {
        return start;
      }
      i++;
      while (i < text.length && _isJsWordPart(text[i])) {
        i++;
      }
      return i;
    }
    hasContent = true;
    i++;
  }
  return start;
}

// ---------------------------------------------------------------------------
// JSX / TSX
// ---------------------------------------------------------------------------

/// Apakah `<` di [index] berada di posisi yang wajar untuk awal elemen JSX.
///
/// Operator perbandingan seperti `a < b` dan generic TypeScript seperti
/// `Array<string>` sengaja tidak dianggap JSX.
bool _isJsxAllowedAt(String text, int index) {
  if (index < 0 || index >= text.length || text[index] != '<') {
    return false;
  }
  final nextIndex = index + 1;
  if (nextIndex >= text.length) {
    return false;
  }
  final next = text[nextIndex];
  if (next != '>' && !_isJsxNameStartChar(next)) {
    return false;
  }
  if (index == 0) {
    return true;
  }
  final previous = text[index - 1];
  if (previous == ' ' ||
      previous == '\t' ||
      previous == '\n' ||
      previous == '\r') {
    var probe = index - 2;
    while (probe >= 0 && (text[probe] == ' ' || text[probe] == '\t')) {
      probe--;
    }
    if (probe >= 0 &&
        text[probe] != '\n' &&
        text[probe] != '\r' &&
        _isJsWordPart(text[probe])) {
      var start = probe;
      while (start >= 0 && _isJsWordPart(text[start])) {
        start--;
      }
      final word = text.substring(start + 1, probe + 1);
      const leadingKeywords = <String>{
        'return',
        'yield',
        'await',
        'case',
        'default',
        'throw',
        'else',
        'do',
      };
      return leadingKeywords.contains(word);
    }
    return true;
  }
  const allowed = '=([{,;:?&|!+-*%~>';
  return allowed.contains(previous);
}

bool _isJsxNameStartChar(String char) {
  if (char.isEmpty) {
    return false;
  }
  final code = char.codeUnitAt(0);
  return (code >= 65 && code <= 90) ||
      (code >= 97 && code <= 122) ||
      char == '_' ||
      char == r'$';
}

bool _isJsxNameChar(String char) {
  if (_isJsxNameStartChar(char)) {
    return true;
  }
  if (char.isEmpty) {
    return false;
  }
  final code = char.codeUnitAt(0);
  return (code >= 48 && code <= 57) ||
      char == '.' ||
      char == ':' ||
      char == '-';
}

int _readJsxNameEnd(String text, int start) {
  var index = start;
  while (index < text.length && _isJsxNameChar(text[index])) {
    index++;
  }
  return index;
}

/// Mencari akhir tag pembuka/penutup JSX mulai dari `<` di [start].
///
/// Mengembalikan indeks setelah `>`, atau `-1` kalau tag tidak lengkap.
int _scanJsxTagEnd(String text, int start) {
  var index = start + 1;
  var quote = '';
  while (index < text.length) {
    final char = text[index];
    if (quote.isNotEmpty) {
      if (char == r'\') {
        index += 2;
        continue;
      }
      if (char == quote) {
        quote = '';
      }
      index++;
      continue;
    }
    if (char == '"' || char == "'") {
      quote = char;
      index++;
      continue;
    }
    if (char == '{') {
      final end = _scanJsxBraceExpression(text, index);
      if (end <= index) {
        return -1;
      }
      index = end;
      continue;
    }
    if (char == '>') {
      return index + 1;
    }
    index++;
  }
  return -1;
}

/// Mencari akhir ekspresi `{...}` di dalam JSX mulai dari `{` di [start].
int _scanJsxBraceExpression(String text, int start) {
  if (start >= text.length || text[start] != '{') {
    return start;
  }
  var index = start + 1;
  var depth = 1;
  var quote = '';
  var blockComment = false;
  var previousIsValue = false;

  while (index < text.length) {
    final char = text[index];
    if (blockComment) {
      if (char == '*' && index + 1 < text.length && text[index + 1] == '/') {
        blockComment = false;
        index += 2;
      } else {
        index++;
      }
      continue;
    }
    if (quote.isNotEmpty) {
      if (char == r'\') {
        index += 2;
        continue;
      }
      if (char == quote) {
        quote = '';
      }
      index++;
      continue;
    }
    if (char == '"' || char == "'") {
      quote = char;
      previousIsValue = true;
      index++;
      continue;
    }
    if (char == '`') {
      final end = _scanJsTemplate(text, index);
      if (end <= index) {
        return -1;
      }
      index = end;
      previousIsValue = true;
      continue;
    }
    if (char == '/' && index + 1 < text.length) {
      final next = text[index + 1];
      if (next == '/') {
        final newline = text.indexOf('\n', index);
        index = newline < 0 ? text.length : newline;
        continue;
      }
      if (next == '*') {
        blockComment = true;
        index += 2;
        continue;
      }
      if (!previousIsValue) {
        final end = _scanJsRegex(text, index);
        if (end > index) {
          index = end;
          previousIsValue = true;
          continue;
        }
      }
      previousIsValue = false;
      index++;
      continue;
    }
    if (_isJsWordStart(char)) {
      var end = index + 1;
      while (end < text.length && _isJsWordPart(text[end])) {
        end++;
      }
      final word = text.substring(index, end);
      previousIsValue = !_jsRegexKeywords.contains(word);
      if (word == 'true' ||
          word == 'false' ||
          word == 'null' ||
          word == 'undefined' ||
          word == 'this' ||
          word == 'super') {
        previousIsValue = true;
      }
      index = end;
      continue;
    }
    if (_isDigit(char)) {
      var end = index + 1;
      while (end < text.length && _isJsNumberPart(text[end])) {
        end++;
      }
      index = end;
      previousIsValue = true;
      continue;
    }
    if (char == '{') {
      depth++;
      previousIsValue = false;
      index++;
      continue;
    }
    if (char == '}') {
      depth--;
      index++;
      if (depth == 0) {
        return index;
      }
      previousIsValue = true;
      continue;
    }
    if (char == ')' || char == ']') {
      previousIsValue = true;
    } else if (!_isSpace(char)) {
      previousIsValue = false;
    }
    index++;
  }
  return -1;
}

/// Mencari indeks setelah elemen JSX yang dimulai di [start].
///
/// Mengembalikan [start] kalau teks di posisi itu bukan elemen JSX yang
/// lengkap (misalnya generic TypeScript atau perbandingan).
int _scanJsxElement(String text, int start) {
  if (start >= text.length || text[start] != '<') {
    return start;
  }
  var index = start + 1;
  if (index >= text.length) {
    return start;
  }

  final stack = <String>[];
  if (text[index] == '>') {
    stack.add('');
    index++;
  } else {
    if (!_isJsxNameStartChar(text[index])) {
      return start;
    }
    final tagEnd = _scanJsxTagEnd(text, start);
    if (tagEnd < 0) {
      return start;
    }
    if (text.substring(start, tagEnd).trimRight().endsWith('/>')) {
      return tagEnd;
    }
    final nameEnd = _readJsxNameEnd(text, index);
    stack.add(text.substring(index, nameEnd));
    index = tagEnd;
  }

  while (index < text.length) {
    final char = text[index];
    if (char == '{') {
      final end = _scanJsxBraceExpression(text, index);
      if (end <= index) {
        return start;
      }
      index = end;
      continue;
    }
    if (char == '<') {
      if (index + 1 < text.length && text[index + 1] == '/') {
        final tagEnd = _scanJsxTagEnd(text, index);
        if (tagEnd < 0 || stack.isEmpty) {
          return start;
        }
        final inner = text.substring(index + 2, tagEnd - 1).trim();
        if (stack.last != inner) {
          return start;
        }
        stack.removeLast();
        index = tagEnd;
        if (stack.isEmpty) {
          return index;
        }
        continue;
      }
      if (index + 1 < text.length && text[index + 1] == '>') {
        stack.add('');
        index += 2;
        continue;
      }
      if (index + 1 < text.length && _isJsxNameStartChar(text[index + 1])) {
        final tagEnd = _scanJsxTagEnd(text, index);
        if (tagEnd < 0) {
          return start;
        }
        final rawTag = text.substring(index, tagEnd);
        if (!rawTag.trimRight().endsWith('/>')) {
          final nameEnd = _readJsxNameEnd(text, index + 1);
          stack.add(text.substring(index + 1, nameEnd));
        }
        index = tagEnd;
        continue;
      }
    }
    index++;
  }
  return start;
}

/// Menata ulang indentasi elemen JSX multi-baris tanpa mengubah isi teks,
/// atribut, atau ekspresi di dalamnya.
String _formatJsxElement(String raw, {required int baseIndent}) {
  if (!raw.contains('\n')) {
    return raw.trimRight();
  }
  final lines = raw.split('\n');
  final output = <String>[];
  var tagDepth = 0;
  var exprDepth = 0;
  var inTag = false;
  var tagClosing = false;
  var tagBraceDepth = 0;
  var tagLastNonSpace = '';
  var quote = '';
  var blockComment = false;
  var lineComment = false;

  for (var lineIndex = 0; lineIndex < lines.length; lineIndex++) {
    final rawLine = lines[lineIndex];
    final content = rawLine.trim();
    if (lineIndex == 0) {
      output.add(rawLine.trimRight());
    } else if (content.isEmpty) {
      output.add('');
    } else {
      var leadingClosers = 0;
      if (!inTag) {
        final closeMatch = RegExp(r'^(?:</[^>\n]*>\s*)+').firstMatch(content);
        if (closeMatch != null) {
          leadingClosers = '</'.allMatches(closeMatch.group(0)!).length;
        }
        final punctMatch = RegExp(r'^[)\]}]+').firstMatch(content);
        if (punctMatch != null) {
          leadingClosers += '}'.allMatches(punctMatch.group(0)!).length;
        }
      }
      var depth = tagDepth + exprDepth - leadingClosers;
      if (depth < 0) {
        depth = 0;
      }
      if (inTag) {
        depth += 1;
      }
      output.add('${'  ' * (baseIndent + depth)}$content');
    }

    final scan = lineIndex == 0 ? rawLine.trimRight() : content;
    for (var i = 0; i < scan.length; i++) {
      final char = scan[i];
      if (lineComment) {
        break;
      }
      if (blockComment) {
        if (char == '*' && i + 1 < scan.length && scan[i + 1] == '/') {
          blockComment = false;
          i++;
        }
        continue;
      }
      if (quote.isNotEmpty) {
        if (char == r'\') {
          i++;
          continue;
        }
        if (char == quote) {
          quote = '';
        }
        continue;
      }
      if (inTag) {
        if (tagBraceDepth > 0 || char == '{') {
          if (tagBraceDepth > 0 && char == '/' && i + 1 < scan.length) {
            if (scan[i + 1] == '/') {
              lineComment = true;
              break;
            }
            if (scan[i + 1] == '*') {
              blockComment = true;
              i++;
              continue;
            }
          }
          if (char == '"' || char == "'" || char == '`') {
            quote = char;
            continue;
          }
          if (char == '{') {
            tagBraceDepth++;
          } else if (char == '}') {
            if (tagBraceDepth > 0) {
              tagBraceDepth--;
            }
          }
          continue;
        }
        if (char == '"' || char == "'") {
          quote = char;
          continue;
        }
        if (char == '{') {
          tagBraceDepth = 1;
          continue;
        }
        if (char == ' ' || char == '\t') {
          continue;
        }
        if (char == '>') {
          if (tagClosing) {
            tagDepth = math.max(0, tagDepth - 1);
          } else if (tagLastNonSpace != '/') {
            tagDepth++;
          }
          inTag = false;
          tagClosing = false;
          tagLastNonSpace = '';
          continue;
        }
        tagLastNonSpace = char;
        continue;
      }

      if (exprDepth > 0) {
        if (char == '"' || char == "'" || char == '`') {
          quote = char;
          continue;
        }
        if (char == '/' && i + 1 < scan.length) {
          if (scan[i + 1] == '/') {
            lineComment = true;
            break;
          }
          if (scan[i + 1] == '*') {
            blockComment = true;
            i++;
            continue;
          }
        }
        if (char == '{') {
          exprDepth++;
          continue;
        }
        if (char == '}') {
          exprDepth = math.max(0, exprDepth - 1);
          continue;
        }
      } else if (char == '{') {
        exprDepth++;
        continue;
      }

      if (char == '<') {
        final isClosing = i + 1 < scan.length && scan[i + 1] == '/';
        final isFragmentOpen = i + 1 < scan.length && scan[i + 1] == '>';
        final isNameStart =
            i + 1 < scan.length && _isJsxNameStartChar(scan[i + 1]);
        final isAllowed = exprDepth == 0 || _isJsxAllowedAt(scan, i);
        if (isClosing || isFragmentOpen || (isNameStart && isAllowed)) {
          inTag = true;
          tagClosing = isClosing;
          tagBraceDepth = 0;
          tagLastNonSpace = '';
          if (isClosing) {
            i++;
          }
          continue;
        }
      }
    }

    lineComment = false;
    if (quote == '"' || quote == "'") {
      quote = '';
    }
  }

  while (output.isNotEmpty && output.last.trim().isEmpty) {
    output.removeLast();
  }
  return output.join('\n');
}

// ---------------------------------------------------------------------------
// HTML
// ---------------------------------------------------------------------------

const Set<String> _voidTags = <String>{
  'area',
  'base',
  'br',
  'col',
  'embed',
  'hr',
  'img',
  'input',
  'link',
  'meta',
  'param',
  'source',
  'track',
  'wbr',
};

const Set<String> _rawTags = <String>{
  'script',
  'style',
  'textarea',
  'pre',
};

const Set<String> _inlineTags = <String>{
  'a',
  'abbr',
  'audio',
  'b',
  'bdi',
  'bdo',
  'br',
  'button',
  'canvas',
  'cite',
  'code',
  'data',
  'del',
  'dfn',
  'em',
  'embed',
  'font',
  'i',
  'iframe',
  'img',
  'input',
  'ins',
  'kbd',
  'label',
  'map',
  'mark',
  'meter',
  'object',
  'output',
  'picture',
  'q',
  's',
  'samp',
  'select',
  'small',
  'source',
  'span',
  'strong',
  'sub',
  'sup',
  'svg',
  'time',
  'track',
  'u',
  'var',
  'video',
  'wbr',
};

const Set<String> _textTags = <String>{
  'caption',
  'dd',
  'dt',
  'figcaption',
  'h1',
  'h2',
  'h3',
  'h4',
  'h5',
  'h6',
  'legend',
  'li',
  'option',
  'p',
  'summary',
  'td',
  'th',
  'title',
};

enum _MarkupKind { text, open, close, comment, doctype, raw }

class _MarkupToken {
  const _MarkupToken(this.kind, this.raw,
      {this.name = '', this.selfClosing = false});

  final _MarkupKind kind;
  final String raw;
  final String name;
  final bool selfClosing;
}

FormatResult _formatMarkup(String text) {
  final normalized = _normalizeNewlines(text);
  if (normalized.trim().isEmpty) {
    return FormatResult.success('');
  }

  final tokens = _tokenizeMarkup(normalized);
  final output = <String>[];
  var depth = 0;
  var current = '';
  var currentDepth = 0;
  String? pendingRawTag;

  void startLine(String value) {
    currentDepth = depth;
    current = value;
  }

  void append(String value) {
    if (current.isEmpty) {
      startLine(value);
    } else {
      current += value;
    }
  }

  void flush() {
    final line = current.trimRight();
    if (line.trim().isNotEmpty) {
      output.add('${'  ' * currentDepth}$line');
    }
    current = '';
  }

  void ownLine(String value) {
    flush();
    output.add('${'  ' * depth}$value');
  }

  void addRawContent(String raw, String tag) {
    var content = raw;
    if (content.startsWith('\n')) {
      content = content.substring(1);
    }
    if (content.endsWith('\n')) {
      content = content.substring(0, content.length - 1);
    }
    if (content.trim().isEmpty) {
      return;
    }

    if (tag == 'style') {
      final formatted = _formatCss(content);
      if (formatted.ok) {
        content = formatted.text!;
      }
    }

    final rawLines = content.split('\n');
    var commonIndent = -1;
    for (final line in rawLines) {
      if (line.trim().isEmpty) {
        continue;
      }
      final indent = line.length - line.trimLeft().length;
      commonIndent = commonIndent < 0 ? indent : math.min(commonIndent, indent);
    }
    if (commonIndent < 0) {
      commonIndent = 0;
    }

    for (final line in rawLines) {
      if (line.trim().isEmpty) {
        output.add('');
        continue;
      }
      final dedented = line.length >= commonIndent
          ? line.substring(commonIndent)
          : line.trimLeft();
      output.add('${'  ' * (depth + 1)}${dedented.trimRight()}');
    }
  }

  for (final token in tokens) {
    switch (token.kind) {
      case _MarkupKind.text:
        if (pendingRawTag != null) {
          addRawContent(token.raw, pendingRawTag);
          pendingRawTag = null;
          continue;
        }

        final leading = RegExp(r'^\s').hasMatch(token.raw);
        final trailing = RegExp(r'\s$').hasMatch(token.raw);
        final compact = token.raw.replaceAll(RegExp(r'\s+'), ' ').trim();
        if (compact.isEmpty) {
          if ((leading || trailing) && current.isNotEmpty) {
            current += ' ';
          }
          continue;
        }

        if (current.isEmpty) {
          startLine(compact);
        } else {
          current += (leading ? ' ' : '') + compact;
        }
        if (trailing) {
          current += ' ';
        }

      case _MarkupKind.open:
        if (_rawTags.contains(token.name) && !token.selfClosing) {
          ownLine(token.raw);
          pendingRawTag = token.name;
          continue;
        }

        if (token.selfClosing || _inlineTags.contains(token.name)) {
          append(token.raw);
        } else {
          ownLine(token.raw);
          depth++;
        }

      case _MarkupKind.close:
        if (_rawTags.contains(token.name)) {
          ownLine(token.raw);
        } else if (_inlineTags.contains(token.name)) {
          append(token.raw);
        } else {
          flush();
          depth = math.max(0, depth - 1);
          output.add('${'  ' * depth}${token.raw}');
        }

      case _MarkupKind.comment:
      case _MarkupKind.doctype:
        flush();
        for (final line in token.raw.split('\n')) {
          output.add('${'  ' * depth}${line.trimRight()}');
        }

      case _MarkupKind.raw:
        flush();
        output.add('${'  ' * depth}${token.raw}');
    }
  }

  flush();
  while (output.isNotEmpty && output.last.trim().isEmpty) {
    output.removeLast();
  }
  return FormatResult.success(_collapseMarkupTextTags(output).join('\n'));
}

List<_MarkupToken> _tokenizeMarkup(String input) {
  final tokens = <_MarkupToken>[];
  var index = 0;

  while (index < input.length) {
    if (input.startsWith('<!--', index)) {
      final end = input.indexOf('-->', index + 4);
      final stop = end < 0 ? input.length : end + 3;
      tokens
          .add(_MarkupToken(_MarkupKind.comment, input.substring(index, stop)));
      index = stop;
      continue;
    }

    if (input.startsWith('<!', index)) {
      final end = _findTagEnd(input, index);
      final stop = end < 0 ? input.length : end + 1;
      tokens
          .add(_MarkupToken(_MarkupKind.doctype, input.substring(index, stop)));
      index = stop;
      continue;
    }

    if (input.startsWith('<?', index)) {
      final end = input.indexOf('?>', index + 2);
      final stop = end < 0 ? input.length : end + 2;
      tokens
          .add(_MarkupToken(_MarkupKind.doctype, input.substring(index, stop)));
      index = stop;
      continue;
    }

    if (input[index] == '<') {
      if (input.startsWith('</', index)) {
        final end = _findTagEnd(input, index);
        if (end < 0) {
          tokens.add(_MarkupToken(_MarkupKind.text, input.substring(index)));
          break;
        }
        final raw = input.substring(index, end + 1);
        final name = RegExp(r'^</\s*([a-zA-Z][\w:.-]*)')
                .firstMatch(raw)
                ?.group(1)
                ?.toLowerCase() ??
            '';
        tokens.add(_MarkupToken(_MarkupKind.close, raw, name: name));
        index = end + 1;
        continue;
      }

      final match = RegExp(r'^<([a-zA-Z][\w:.-]*)').firstMatch(
        input.substring(index, math.min(index + 64, input.length)),
      );
      if (match == null) {
        final next = input.indexOf('<', index + 1);
        final stop = next < 0 ? input.length : next;
        tokens
            .add(_MarkupToken(_MarkupKind.text, input.substring(index, stop)));
        index = stop;
        continue;
      }

      final end = _findTagEnd(input, index);
      if (end < 0) {
        tokens.add(_MarkupToken(_MarkupKind.text, input.substring(index)));
        break;
      }

      final openStart = index;
      final raw = input.substring(index, end + 1);
      final name = match.group(1)!.toLowerCase();
      final selfClosing =
          input.substring(index, end + 1).trimRight().endsWith('/>') ||
              _voidTags.contains(name);
      index = end + 1;

      if (!selfClosing && (name == 'pre' || name == 'textarea')) {
        final lower = input.toLowerCase();
        final closeIndex = lower.indexOf('</$name', index);
        if (closeIndex < 0) {
          tokens.add(
            _MarkupToken(
              _MarkupKind.raw,
              input.substring(openStart),
              name: name,
            ),
          );
          index = input.length;
        } else {
          final closeEnd = input.indexOf('>', closeIndex);
          final stop = closeEnd < 0 ? input.length : closeEnd + 1;
          tokens.add(
            _MarkupToken(
              _MarkupKind.raw,
              input.substring(openStart, stop),
              name: name,
            ),
          );
          index = stop;
        }
        continue;
      }

      tokens.add(
        _MarkupToken(
          _MarkupKind.open,
          raw,
          name: name,
          selfClosing: selfClosing,
        ),
      );

      if (!selfClosing && _rawTags.contains(name)) {
        final lower = input.toLowerCase();
        final closeIndex = lower.indexOf('</$name', index);
        if (closeIndex < 0) {
          tokens.add(_MarkupToken(_MarkupKind.text, input.substring(index)));
          index = input.length;
        } else {
          tokens.add(
            _MarkupToken(_MarkupKind.text, input.substring(index, closeIndex)),
          );
          index = closeIndex;
        }
      }
      continue;
    }

    final next = input.indexOf('<', index + 1);
    final stop = next < 0 ? input.length : next;
    tokens.add(_MarkupToken(_MarkupKind.text, input.substring(index, stop)));
    index = stop;
  }

  return tokens;
}

List<String> _collapseMarkupTextTags(List<String> lines) {
  if (lines.length < 3) {
    return lines;
  }

  final result = <String>[];
  var index = 0;
  while (index < lines.length) {
    if (index + 2 < lines.length) {
      final open = lines[index];
      final middle = lines[index + 1];
      final close = lines[index + 2];
      final match = RegExp(
        r'^(\s*)<([a-zA-Z][\w:.-]*)([^>]*)>$',
      ).firstMatch(open);

      if (match != null) {
        final indent = match.group(1)!;
        final tag = match.group(2)!.toLowerCase();
        final attrs = match.group(3) ?? '';
        final closeTrimmed = close.trim().toLowerCase();

        if (_textTags.contains(tag) &&
            !attrs.trimRight().endsWith('/') &&
            closeTrimmed == '</$tag>' &&
            _indentOf(close) == indent &&
            _collapseableMarkupLine(middle)) {
          result.add(
            '$indent${open.trimLeft()}${middle.trim()}${close.trimLeft()}',
          );
          index += 3;
          continue;
        }
      }
    }

    result.add(lines[index]);
    index++;
  }

  return result;
}

String _indentOf(String line) =>
    line.substring(0, line.length - line.trimLeft().length);

bool _collapseableMarkupLine(String line) {
  for (final match in RegExp(r'<\s*/?\s*([a-zA-Z][\w:.-]*)').allMatches(line)) {
    final tag = match.group(1)!.toLowerCase();
    if (!_inlineTags.contains(tag) && !_textTags.contains(tag)) {
      return false;
    }
  }
  return true;
}

int _findTagEnd(String input, int start) {
  var quote = '';
  for (var index = start; index < input.length; index++) {
    final char = input[index];
    if (quote.isNotEmpty) {
      if (char == quote) {
        quote = '';
      } else if (char == r'\' && index + 1 < input.length) {
        index++;
      }
      continue;
    }
    if (char == '"' || char == "'") {
      quote = char;
    } else if (char == '>') {
      return index;
    }
  }
  return -1;
}

String _normalizeNewlines(String text) =>
    text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
