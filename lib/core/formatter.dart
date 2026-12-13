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
