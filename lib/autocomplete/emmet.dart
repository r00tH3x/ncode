/// Emmet-lite: perluasan singkatan HTML seperti `!`, `div.container`,
/// `ul>li*3`, atau `a#home.link`.
///
/// Ini bukan implementasi Emmet penuh. Tujuannya menutup kebutuhan paling
/// sering di HP: boilerplate HTML, elemen dengan class/id, anak, dan repetisi.
class EmmetExpander {
  const EmmetExpander._();

  /// Penanda posisi kursor setelah ekspansi.
  static const String cursorMarker = r'$0';

  static const Set<String> _voidTags = <String>{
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

  static const Map<String, String> _aliases = <String, String>{
    '!': r'''<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>Dokumen</title>
</head>
<body>
  $0
</body>
</html>''',
    'html:5': r'''<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>Dokumen</title>
</head>
<body>
  $0
</body>
</html>''',
    'link:css': r'<link rel="stylesheet" href="style.css">$0',
    'script:src': r'<script src="app.js"></script>$0',
    'script:module': r'<script type="module" src="app.js"></script>$0',
    'meta:vp':
        r'<meta name="viewport" content="width=device-width, initial-scale=1.0">$0',
    'meta:charset': r'<meta charset="UTF-8">$0',
    'input:text': r'<input type="text" name="" id="">$0',
    'input:email': r'<input type="email" name="" id="">$0',
    'input:password': r'<input type="password" name="" id="">$0',
    'input:number': r'<input type="number" name="" id="">$0',
    'input:checkbox': r'<input type="checkbox" name="" id="">$0',
    'btn': r'<button type="button">$0</button>',
    'a:link': r'<a href="$0">Tautan</a>',
    'a:mail': r'<a href="mailto:">$0</a>',
    'img': r'<img src="" alt="$0">',
  };

  /// Apakah singkatan ini layak ditawarkan sebagai Emmet.
  ///
  /// Tag biasa seperti `div` sengaja dibiarkan ke autocomplete tag supaya
  /// pengguna tetap mendapat saran tag HTML yang lengkap.
  static bool shouldOffer(String abbreviation) {
    if (abbreviation.isEmpty || abbreviation.length > 80) {
      return false;
    }
    if (_aliases.containsKey(abbreviation)) {
      return true;
    }
    final hasStructure = abbreviation.contains('.') ||
        abbreviation.contains('#') ||
        abbreviation.contains('>') ||
        abbreviation.contains('+') ||
        abbreviation.contains('*') ||
        abbreviation.contains('[') ||
        abbreviation.contains('{');
    if (!hasStructure) {
      return false;
    }
    return !abbreviation.endsWith('.') &&
        !abbreviation.endsWith('#') &&
        !abbreviation.endsWith('>') &&
        !abbreviation.endsWith('+') &&
        !abbreviation.endsWith('*') &&
        !abbreviation.endsWith('[') &&
        !abbreviation.endsWith('{') &&
        !abbreviation.endsWith('=');
  }

  /// Hasil ekspansi, atau `null` kalau singkatan tidak valid.
  static String? expand(String abbreviation) {
    final source = abbreviation.trim();
    if (source.isEmpty) {
      return null;
    }

    final alias = _aliases[source];
    if (alias != null) {
      return alias;
    }

    try {
      final nodes = _Parser(source).parse();
      if (nodes.isEmpty) {
        return null;
      }

      final buffer = StringBuffer();
      var cursorWritten = false;
      for (final node in nodes) {
        _render(
          node,
          buffer,
          0,
          onCursor: () => cursorWritten = true,
          cursorWritten: () => cursorWritten,
        );
        buffer.writeln();
      }

      var result = buffer.toString().trimRight();
      if (!cursorWritten) {
        result = '$result$cursorMarker';
      }
      return result;
    } on FormatException {
      return null;
    }
  }

  static void _render(
    _Node node,
    StringBuffer buffer,
    int depth, {
    required void Function() onCursor,
    required bool Function() cursorWritten,
  }) {
    final indent = '  ' * depth;
    final attributes = _renderAttributes(node);
    final isVoid = _voidTags.contains(node.tag.toLowerCase());

    buffer.write('$indent<${node.tag}$attributes');
    if (isVoid) {
      buffer.write('>');
      return;
    }
    buffer.write('>');

    final text = node.text;
    if (text != null && text.isNotEmpty) {
      buffer.write(text);
    } else if (node.children.isEmpty) {
      if (!cursorWritten()) {
        buffer.write(cursorMarker);
        onCursor();
      }
    } else {
      buffer.writeln();
      for (final child in node.children) {
        _render(
          child,
          buffer,
          depth + 1,
          onCursor: onCursor,
          cursorWritten: cursorWritten,
        );
        buffer.writeln();
      }
      buffer.write(indent);
    }

    buffer.write('</${node.tag}>');
  }

  static String _renderAttributes(_Node node) {
    final parts = <String>[];
    if (node.id != null && node.id!.isNotEmpty) {
      parts.add('id="${node.id}"');
    }
    if (node.classes.isNotEmpty) {
      parts.add('class="${node.classes.join(' ')}"');
    }
    for (final attribute in node.attributes) {
      final trimmed = attribute.trim();
      if (trimmed.isEmpty) {
        continue;
      }
      if (trimmed.endsWith('=')) {
        parts.add('$trimmed""');
      } else {
        parts.add(trimmed);
      }
    }
    return parts.isEmpty ? '' : ' ${parts.join(' ')}';
  }

  static bool _isTagChar(String char) {
    final code = char.codeUnitAt(0);
    return (code >= 65 && code <= 90) ||
        (code >= 97 && code <= 122) ||
        (code >= 48 && code <= 57) ||
        char == '-' ||
        char == '_';
  }

  static bool _isNameChar(String char) {
    final code = char.codeUnitAt(0);
    return (code >= 65 && code <= 90) ||
        (code >= 97 && code <= 122) ||
        (code >= 48 && code <= 57) ||
        char == '-' ||
        char == '_';
  }
}

class _Node {
  _Node(this.tag);

  final String tag;
  String? id;
  String? text;
  final List<String> classes = <String>[];
  final List<String> attributes = <String>[];
  final List<_Node> children = <_Node>[];

  _Node clone() {
    final copy = _Node(tag)
      ..id = id
      ..text = text;
    copy.classes.addAll(classes);
    copy.attributes.addAll(attributes);
    copy.children.addAll(children.map((child) => child.clone()));
    return copy;
  }
}

class _Parser {
  _Parser(this.source);

  final String source;
  int _index = 0;

  bool get _done => _index >= source.length;

  String get _current => source[_index];

  List<_Node> parse() {
    final nodes = _parseSiblings();
    if (!_done) {
      throw FormatException('Karakter tersisa: ${source.substring(_index)}');
    }
    return nodes;
  }

  List<_Node> _parseSiblings() {
    final result = <_Node>[];

    while (!_done) {
      final terms = _parseTermWithRepeat();
      if (terms.isEmpty) {
        break;
      }

      if (!_done && _current == '>') {
        _index++;
        final children = _parseSiblings();
        for (final term in terms) {
          term.children.addAll(children.map((child) => child.clone()));
        }
      }

      result.addAll(terms);

      if (!_done && _current == '+') {
        _index++;
        continue;
      }
      break;
    }

    return result;
  }

  List<_Node> _parseTermWithRepeat() {
    final base = _parseTerm();
    if (base == null) {
      return const <_Node>[];
    }

    var count = 1;
    if (!_done && _current == '*') {
      _index++;
      final start = _index;
      while (!_done && _isDigit(_current)) {
        _index++;
      }
      if (start == _index) {
        throw const FormatException('Jumlah pengulangan kosong');
      }
      count = int.parse(source.substring(start, _index)).clamp(1, 100).toInt();
    }

    return List<_Node>.generate(count, (_) => base.clone(), growable: false);
  }

  _Node? _parseTerm() {
    if (_done) {
      return null;
    }

    final tagBuffer = StringBuffer();
    while (!_done && EmmetExpander._isTagChar(_current)) {
      tagBuffer.write(_current);
      _index++;
    }

    if (tagBuffer.isEmpty &&
        _current != '.' &&
        _current != '#' &&
        _current != '[' &&
        _current != '{') {
      return null;
    }

    final node = _Node(tagBuffer.isEmpty ? 'div' : tagBuffer.toString());

    while (!_done) {
      switch (_current) {
        case '.':
          _index++;
          final name = _readName();
          if (name.isEmpty) {
            throw const FormatException('Nama class kosong');
          }
          node.classes.add(name);
        case '#':
          _index++;
          final name = _readName();
          if (name.isEmpty) {
            throw const FormatException('Nama id kosong');
          }
          node.id = name;
        case '[':
          _index++;
          node.attributes.addAll(_readAttributes());
        default:
          break;
      }
      if (_done || (_current != '.' && _current != '#' && _current != '[')) {
        break;
      }
    }

    if (!_done && _current == '{') {
      _index++;
      final start = _index;
      while (!_done && _current != '}') {
        _index++;
      }
      if (_done) {
        throw const FormatException('Kurung kurawal belum ditutup');
      }
      node.text = source.substring(start, _index);
      _index++;
    }

    return node;
  }

  String _readName() {
    final start = _index;
    while (!_done && EmmetExpander._isNameChar(_current)) {
      _index++;
    }
    return source.substring(start, _index);
  }

  List<String> _readAttributes() {
    final result = <String>[];
    final buffer = StringBuffer();
    String? quote;

    while (!_done) {
      final char = _current;
      _index++;

      if (quote != null) {
        if (char == quote) {
          quote = null;
        } else {
          buffer.write(char);
        }
      } else if (char == '"' || char == "'") {
        quote = char;
      } else if (char == ']') {
        break;
      } else if (char == ' ') {
        if (buffer.isNotEmpty) {
          result.add(buffer.toString());
          buffer.clear();
        }
      } else {
        buffer.write(char);
      }
    }

    if (buffer.isNotEmpty) {
      result.add(buffer.toString());
    }
    return result;
  }

  bool _isDigit(String char) {
    final code = char.codeUnitAt(0);
    return code >= 48 && code <= 57;
  }
}
