/// Helper leksikal murni untuk konteks semantik (token, atribut class/id).
library;

/// Satu token identifier di dalam teks.
class TextToken {
  const TextToken({
    required this.text,
    required this.start,
    required this.end,
  });

  final String text;
  final int start;
  final int end;
}

bool _isIdentifierStart(int code) =>
    (code >= 65 && code <= 90) ||
    (code >= 97 && code <= 122) ||
    code == 95 ||
    code == 36;

bool _isIdentifierPart(int code, {required bool allowHyphen}) =>
    _isIdentifierStart(code) ||
    (code >= 48 && code <= 57) ||
    (allowHyphen && code == 45);

/// Token identifier di sekitar [cursor].
///
/// Kalau kursor berada tepat di akhir token, token di kirinya yang diambil.
TextToken? identifierTokenAt(
  String text,
  int cursor, {
  bool allowHyphen = false,
}) {
  if (text.isEmpty) {
    return null;
  }
  final safeCursor = cursor.clamp(0, text.length).toInt();
  var start = safeCursor;
  while (start > 0 &&
      _isIdentifierPart(
        text.codeUnitAt(start - 1),
        allowHyphen: allowHyphen,
      )) {
    start--;
  }
  var end = safeCursor;
  while (end < text.length &&
      _isIdentifierPart(
        text.codeUnitAt(end),
        allowHyphen: allowHyphen,
      )) {
    end++;
  }
  if (end == start) {
    return null;
  }
  if (!_isIdentifierStart(text.codeUnitAt(start))) {
    return null;
  }
  return TextToken(
    text: text.substring(start, end),
    start: start,
    end: end,
  );
}

/// Nilai atribut class/className/id yang sedang diedit beserta posisi awal.
class AttributeValueContext {
  const AttributeValueContext({
    required this.attribute,
    required this.valuePrefix,
    required this.valueStart,
  });

  /// `class`, `className`, atau `id`.
  final String attribute;

  /// Isi atribut dari awal nilai sampai posisi kursor.
  final String valuePrefix;

  /// Offset absolut awal nilai di dalam dokumen.
  final int valueStart;
}

final RegExp _htmlClassAttr = RegExp(
  r'''\bclass\s*=\s*(?:"([^"]*)|'([^']*))''',
  caseSensitive: false,
);
final RegExp _htmlIdAttr = RegExp(
  r'''\bid\s*=\s*(?:"([^"]*)|'([^']*))''',
  caseSensitive: false,
);
final RegExp _jsxClassQuoted = RegExp(
  r'''\bclassName\s*=\s*(?:"([^"]*)|'([^']*))''',
);
final RegExp _jsxClassBrace = RegExp(
  r'''\bclassName\s*=\s*\{\s*["'`]([^"'`]*)''',
);
final RegExp _jsxIdQuoted = RegExp(
  r'''\bid\s*=\s*(?:"([^"]*)|'([^']*))''',
);
final RegExp _jsxIdBrace = RegExp(
  r'''\bid\s*=\s*\{\s*["'`]([^"'`]*)''',
);

AttributeValueContext? _lastAttributeMatch(
  String before,
  RegExp pattern,
  String attribute,
) {
  // Batasi jendela supaya tidak memindai seluruh file raksasa.
  final windowStart = before.length > 1200 ? before.length - 1200 : 0;
  final window = before.substring(windowStart);
  final matches = pattern.allMatches(window).toList(growable: false);
  if (matches.isEmpty) {
    return null;
  }
  final match = matches.last;
  final value = match.group(1) ?? match.group(2) ?? '';
  // Nilai yang cocok harus berakhir tepat di kursor (masih di dalam kutip).
  if (match.end != window.length) {
    return null;
  }
  final valueStart = windowStart + match.end - value.length;
  return AttributeValueContext(
    attribute: attribute,
    valuePrefix: value,
    valueStart: valueStart,
  );
}

/// Konteks atribut class/className/id kalau kursor berada di dalam nilainya.
///
/// Untuk JSX/TSX, bentuk `className="..."`, `className='...'`, dan
/// `className={"..."}` / `className={'...'}` / `` className={`...` `` didukung.
AttributeValueContext? classAttributeValueAt(
  String text,
  int cursor,
  String languageId,
) {
  if (languageId != 'html' && languageId != 'jsx' && languageId != 'tsx') {
    return null;
  }
  final safeCursor = cursor.clamp(0, text.length).toInt();
  final before = text.substring(0, safeCursor);

  if (languageId == 'html') {
    final classMatch = _lastAttributeMatch(before, _htmlClassAttr, 'class');
    if (classMatch != null) {
      return classMatch;
    }
    return _lastAttributeMatch(before, _htmlIdAttr, 'id');
  }

  final classMatch = _lastAttributeMatch(
        before,
        _jsxClassQuoted,
        'className',
      ) ??
      _lastAttributeMatch(before, _jsxClassBrace, 'className');
  if (classMatch != null) {
    return classMatch;
  }
  return _lastAttributeMatch(before, _jsxIdQuoted, 'id') ??
      _lastAttributeMatch(before, _jsxIdBrace, 'id');
}

/// Token terakhir yang sedang diketik di dalam nilai atribut.
///
/// Mengembalikan token kosong dengan `start == end == cursor` kalau kursor
/// berada setelah spasi (siap mengetik class baru).
TextToken classValueTypingToken(AttributeValueContext context, int cursor) {
  final value = context.valuePrefix;
  if (value.isNotEmpty && _isWhitespace(value.codeUnitAt(value.length - 1))) {
    return TextToken(text: '', start: cursor, end: cursor);
  }
  var tokenStart = value.length;
  while (tokenStart > 0 && _isClassChar(value.codeUnitAt(tokenStart - 1))) {
    tokenStart--;
  }
  return TextToken(
    text: value.substring(tokenStart),
    start: context.valueStart + tokenStart,
    end: cursor,
  );
}

bool _isWhitespace(int code) =>
    code == 32 || code == 9 || code == 10 || code == 13;

bool _isClassChar(int code) =>
    (code >= 65 && code <= 90) ||
    (code >= 97 && code <= 122) ||
    (code >= 48 && code <= 57) ||
    code == 45 ||
    code == 95;
