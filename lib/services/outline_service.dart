/// Simbol yang bisa dilompati lewat panel outline dokumen.
enum OutlineKind {
  classType,
  function,
  heading,
  selector,
  element,
  key,
  module
}

class OutlineSymbol {
  const OutlineSymbol({
    required this.label,
    required this.kind,
    required this.offset,
    required this.line,
    this.depth = 0,
    this.detail = '',
  });

  final String label;
  final OutlineKind kind;

  /// Offset karakter di dalam dokumen (untuk memindahkan kursor).
  final int offset;

  /// Nomor baris 1-based.
  final int line;

  /// Kedalaman untuk indentasi tampilan.
  final int depth;

  /// Keterangan tambahan, misalnya `<section>` atau `fungsi`.
  final String detail;
}

/// Mengekstrak daftar simbol dari teks dokumen.
///
/// Deteksi bersifat ringan (regex) dan sengaja toleran: tujuannya membantu
/// navigasi, bukan menggantikan parser bahasa.
List<OutlineSymbol> extractOutline({
  required String languageId,
  required String text,
}) {
  if (text.trim().isEmpty) {
    return const <OutlineSymbol>[];
  }

  final index = _LineIndex(text);
  final symbols = <OutlineSymbol>[];

  void add(
    String label,
    OutlineKind kind,
    int offset, {
    int? depth,
    String? detail,
  }) {
    final clean = label.trim();
    if (clean.isEmpty || symbols.length >= 400) {
      return;
    }
    symbols.add(
      OutlineSymbol(
        label: clean,
        kind: kind,
        offset: offset,
        line: index.lineOf(offset),
        depth: (depth ?? 0).clamp(0, 10),
        detail: detail ?? '',
      ),
    );
  }

  void addMatches(
    RegExp pattern,
    int labelGroup,
    OutlineKind kind, {
    int indentWidth = 2,
    String detail = '',
    Set<String>? blocked,
  }) {
    for (final match in pattern.allMatches(text)) {
      final label = match.group(labelGroup)?.trim() ?? '';
      if (blocked != null && blocked.contains(label.toLowerCase())) {
        continue;
      }
      add(
        label,
        kind,
        match.start,
        depth: _depthAt(text, match.start, indentWidth),
        detail: detail,
      );
    }
  }

  switch (languageId) {
    case 'html':
      _extractHtml(text, add);
    case 'css':
    case 'scss':
      _extractCss(text, add, indentWidth: 2);
    case 'markdown':
      for (final match in RegExp(
        r'^(#{1,6})[ \t]+(.+?)[ \t]*#*[ \t]*$',
        multiLine: true,
      ).allMatches(text)) {
        final level = match.group(1)!.length;
        add(
          _stripMarkdown(match.group(2) ?? ''),
          OutlineKind.heading,
          match.start,
          depth: level - 1,
          detail: 'Heading $level',
        );
      }
    case 'json':
      for (final match in RegExp(
        r'^([ \t]*)"([^"/\\]|\\.)*"[ \t]*:',
        multiLine: true,
      ).allMatches(text)) {
        final raw = match.group(0)!;
        final keyMatch = RegExp(r'"((?:[^"\\]|\\.)*)"').firstMatch(raw);
        if (keyMatch == null) {
          continue;
        }
        add(
          '"${keyMatch.group(1)}"',
          OutlineKind.key,
          match.start,
          depth: _depthAt(text, match.start, 2),
          detail: 'Key JSON',
        );
      }
    case 'dart':
      addMatches(
        RegExp(
          r'^\s*(?:abstract\s+|base\s+|final\s+|sealed\s+|interface\s+|mixin\s+)*(class|mixin|enum|extension)\s+([A-Za-z_]\w*)',
          multiLine: true,
        ),
        2,
        OutlineKind.classType,
        indentWidth: 2,
        detail: 'Deklarasi',
      );
      addMatches(
        RegExp(
          r'^\s*(?:@\w+(?:\([^)]*\))?\s*)*(?:static\s+|external\s+|abstract\s+|late\s+)*(?:[\w<>\[\],?.\s]+\s+)?([a-zA-Z_]\w*)\s*\([^;{}]*\)\s*(?:async\*?|sync\*?)?\s*(?:\{|=>)',
          multiLine: true,
        ),
        1,
        OutlineKind.function,
        indentWidth: 2,
        detail: 'Fungsi/metode',
        blocked: _controlWords,
      );
      addMatches(
        RegExp(
          r'^\s*(?:[\w<>\[\],?.\s]+\s+)?(?:get|set)\s+([a-zA-Z_]\w*)',
          multiLine: true,
        ),
        1,
        OutlineKind.function,
        indentWidth: 2,
        detail: 'Getter/setter',
      );
    case 'js':
    case 'ts':
    case 'jsx':
    case 'tsx':
      addMatches(
        RegExp(
          r'^\s*(?:export\s+(?:default\s+)?)?(?:abstract\s+)?(class|interface|enum|type)\s+([A-Za-z_$][\w$]*)',
          multiLine: true,
        ),
        2,
        OutlineKind.classType,
        detail: 'Deklarasi',
      );
      addMatches(
        RegExp(
          r'^\s*(?:export\s+(?:default\s+)?)?(?:async\s+)?function\s*\*?\s*([A-Za-z_$][\w$]*)',
          multiLine: true,
        ),
        1,
        OutlineKind.function,
        detail: 'Fungsi',
      );
      addMatches(
        RegExp(
          r'^\s*(?:export\s+)?(?:const|let|var)\s+([A-Za-z_$][\w$]*)\s*=\s*(?:async\s*)?(?:\([^)]*\)|[A-Za-z_$][\w$]*)\s*=>',
          multiLine: true,
        ),
        1,
        OutlineKind.function,
        detail: 'Fungsi panah',
      );
      addMatches(
        RegExp(
          r'^\s{2,}(?:static\s+)?(?:async\s+)?(?:get\s+|set\s+)?([A-Za-z_$][\w$]*)\s*\([^;{}]*\)\s*\{',
          multiLine: true,
        ),
        1,
        OutlineKind.function,
        indentWidth: 2,
        detail: 'Metode',
        blocked: _controlWords,
      );
      if (languageId == 'jsx' || languageId == 'tsx') {
        addMatches(
          RegExp(
            r'^\s*(?:export\s+(?:default\s+)?)?(?:const|let|var)\s+([A-Za-z_$][\w$]*)\s*(?::[^=\n]+)?=\s*(?:async\s*)?(?:\([^)]*\)|[A-Za-z_$][\w$]*)\s*(?::[^=\n]+)?=>',
            multiLine: true,
          ),
          1,
          OutlineKind.function,
          detail: 'Komponen',
        );
        addMatches(
          RegExp(
            r'^\s*(?:export\s+)?(?:const|let|var)\s+([A-Za-z_$][\w$]*)\s*=\s*(?:React\.)?(?:memo|forwardRef)\s*\(',
            multiLine: true,
          ),
          1,
          OutlineKind.function,
          detail: 'Komponen',
        );
        final seenComponents = <String>{};
        for (final match in RegExp(
          r'<([A-Z][A-Za-z0-9_$]*(?:\.[A-Za-z0-9_$]+)*)(?=[\s/>])',
        ).allMatches(text)) {
          final name = match.group(1)!;
          if (name.length == 1 || !seenComponents.add(name)) {
            continue;
          }
          add(
            '<$name>',
            OutlineKind.element,
            match.start,
            detail: 'Komponen JSX',
          );
        }
      }
    case 'python':
      addMatches(
        RegExp(
          r'^\s*(?:async\s+)?def\s+([A-Za-z_]\w*)',
          multiLine: true,
        ),
        1,
        OutlineKind.function,
        indentWidth: 4,
        detail: 'Fungsi',
      );
      addMatches(
        RegExp(r'^\s*class\s+([A-Za-z_]\w*)', multiLine: true),
        1,
        OutlineKind.classType,
        indentWidth: 4,
        detail: 'Kelas',
      );
    case 'java':
    case 'cs':
      addMatches(
        RegExp(
          r'^\s*(?:(?:public|protected|private|static|final|abstract|sealed|partial)\s+)*(class|interface|enum|record|struct)\s+([A-Za-z_]\w*)',
          multiLine: true,
        ),
        2,
        OutlineKind.classType,
        detail: 'Deklarasi',
      );
      addMatches(
        RegExp(
          r'^\s*(?:@\w+(?:\([^)]*\))?\s*)*(?:(?:public|protected|private|static|final|abstract|synchronized|native|default|virtual|override|async|internal|extern|unsafe)\s+)*(?:[\w<>\[\],?.]+\s+)?([A-Za-z_]\w*)\s*\([^;{}]*\)\s*(?:throws\s+[\w,.\s]+)?\{',
          multiLine: true,
        ),
        1,
        OutlineKind.function,
        indentWidth: 2,
        detail: 'Metode',
        blocked: _controlWords,
      );
    case 'kotlin':
      addMatches(
        RegExp(
          r'^\s*(?:(?:public|private|protected|internal|open|abstract|sealed|data|enum|annotation|inner|value)\s+)*(class|interface|object)\s+([A-Za-z_]\w*)',
          multiLine: true,
        ),
        2,
        OutlineKind.classType,
        detail: 'Deklarasi',
      );
      addMatches(
        RegExp(
          r'^\s*(?:(?:public|private|protected|internal|open|override|suspend|inline|operator|infix|tailrec|external|abstract|final)\s+)*fun\s+(?:<[^>]+>\s*)?(?:[\w.]+\.)?([A-Za-z_]\w*)\s*\(',
          multiLine: true,
        ),
        1,
        OutlineKind.function,
        indentWidth: 2,
        detail: 'Fungsi',
      );
    case 'swift':
      addMatches(
        RegExp(
          r'^\s*(?:(?:public|private|internal|fileprivate|open)\s+)?(class|struct|enum|protocol|extension)\s+([A-Za-z_]\w*)',
          multiLine: true,
        ),
        2,
        OutlineKind.classType,
        detail: 'Deklarasi',
      );
      addMatches(
        RegExp(
          r'^\s*(?:(?:public|private|internal|fileprivate|open|static|class|override|mutating|nonmutating|async|throws)\s+)*func\s+([A-Za-z_]\w*)',
          multiLine: true,
        ),
        1,
        OutlineKind.function,
        indentWidth: 2,
        detail: 'Fungsi',
      );
    case 'cpp':
      addMatches(
        RegExp(
          r'^\s*(?:template\s*<[^>]*>\s*)?(?:class|struct|enum(?:\s+class)?|union)\s+([A-Za-z_]\w*)',
          multiLine: true,
        ),
        1,
        OutlineKind.classType,
        detail: 'Deklarasi',
      );
      addMatches(
        RegExp(
          r'^\s*(?:[\w:<>*&,\s]+\s+)?([A-Za-z_]\w*)\s*\([^;{}]*\)\s*(?:const\s*)?(?:noexcept\s*)?\{',
          multiLine: true,
        ),
        1,
        OutlineKind.function,
        indentWidth: 2,
        detail: 'Fungsi/metode',
        blocked: _controlWords,
      );
    case 'go':
      addMatches(
        RegExp(
          r'^\s*type\s+([A-Za-z_]\w*)\s+(struct|interface)',
          multiLine: true,
        ),
        1,
        OutlineKind.classType,
        detail: 'Tipe',
      );
      addMatches(
        RegExp(r'^\s*func\s+(?:\([^)]*\)\s*)?([A-Za-z_]\w*)\s*\(',
            multiLine: true),
        1,
        OutlineKind.function,
        indentWidth: 2,
        detail: 'Fungsi',
      );
    case 'rust':
      addMatches(
        RegExp(
          r'^\s*(?:pub(?:\([^)]*\))?\s+)?(?:async\s+)?(?:const\s+)?(?:unsafe\s+)?fn\s+([A-Za-z_]\w*)',
          multiLine: true,
        ),
        1,
        OutlineKind.function,
        indentWidth: 4,
        detail: 'Fungsi',
      );
      addMatches(
        RegExp(
          r'^\s*(?:pub(?:\([^)]*\))?\s+)?(?:struct|enum|trait|union)\s+([A-Za-z_]\w*)',
          multiLine: true,
        ),
        1,
        OutlineKind.classType,
        detail: 'Deklarasi',
      );
    case 'php':
      addMatches(
        RegExp(
          r'^\s*(?:(?:abstract|final|readonly)\s+)*(class|interface|trait|enum)\s+([A-Za-z_]\w*)',
          multiLine: true,
        ),
        2,
        OutlineKind.classType,
        detail: 'Deklarasi',
      );
      addMatches(
        RegExp(
          r'^\s*(?:(?:public|protected|private|static|final|abstract)\s+)*function\s+([A-Za-z_]\w*)',
          multiLine: true,
        ),
        1,
        OutlineKind.function,
        indentWidth: 2,
        detail: 'Fungsi/metode',
      );
    case 'ruby':
      addMatches(
        RegExp(
          r'^\s*(class|module|def)\s+([A-Za-z_]\w*[!?=]?)',
          multiLine: true,
        ),
        2,
        OutlineKind.classType,
        indentWidth: 2,
        detail: 'Deklarasi',
      );
    case 'bash':
    case 'shell':
      addMatches(
        RegExp(
          r'^\s*(?:function\s+)?([A-Za-z_]\w*)\s*\(\)\s*\{',
          multiLine: true,
        ),
        1,
        OutlineKind.function,
        detail: 'Fungsi',
      );
  }

  symbols.sort((a, b) => a.offset.compareTo(b.offset));
  final seen = <String>{};
  return symbols
      .where((symbol) => seen.add('${symbol.offset}:${symbol.label}'))
      .toList(growable: false);
}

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

const Set<String> _controlWords = <String>{
  'if',
  'else',
  'for',
  'while',
  'do',
  'switch',
  'case',
  'catch',
  'try',
  'finally',
  'return',
  'throw',
  'new',
  'with',
  'when',
  'assert',
  'print',
  'echo',
  'require',
  'include',
  'sizeof',
  'delete',
  'await',
  'yield',
  'super',
  'this',
};

void _extractHtml(
  String text,
  void Function(
    String label,
    OutlineKind kind,
    int offset, {
    int? depth,
    String? detail,
  }) add,
) {
  final tagPattern = RegExp(
    r'<\s*(/)?\s*([a-zA-Z][\w:.-]*)([^>]*?)(/?)>',
    multiLine: true,
  );
  const headingTags = <String>{'h1', 'h2', 'h3', 'h4', 'h5', 'h6'};
  const landmarkTags = <String>{
    'main',
    'header',
    'footer',
    'nav',
    'section',
    'article',
    'aside',
    'form',
    'table',
    'dialog',
  };

  var depth = 0;

  for (final match in tagPattern.allMatches(text)) {
    final closing = match.group(1) != null;
    final tag = match.group(2)!.toLowerCase();
    final attrs = match.group(3) ?? '';
    final selfClosing =
        (match.group(4) ?? '').isNotEmpty || _voidTags.contains(tag);

    if (closing) {
      if (depth > 0) {
        depth--;
      }
      continue;
    }

    final symbolDepth = depth;
    if (!selfClosing) {
      depth++;
    }

    if (headingTags.contains(tag)) {
      final level = int.parse(tag.substring(1));
      final end = text.toLowerCase().indexOf('</$tag', match.end);
      final rawContent = text.substring(
        match.end,
        end < 0 ? text.length : end,
      );
      final label = _stripTags(rawContent);
      add(
        label.isEmpty ? '<$tag>' : label,
        OutlineKind.heading,
        match.start,
        depth: level - 1,
        detail: 'Heading $level',
      );
      continue;
    }

    final idMatch = RegExp(
      r'''\bid\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>]+))''',
    ).firstMatch(attrs);
    final id = idMatch?.group(1) ?? idMatch?.group(2) ?? idMatch?.group(3);
    if (id != null && id.trim().isNotEmpty) {
      add(
        '#${id.trim()}',
        OutlineKind.element,
        match.start,
        depth: symbolDepth,
        detail: '<$tag>',
      );
      continue;
    }

    if (tag == 'title') {
      final end = text.toLowerCase().indexOf('</title', match.end);
      final label = _stripTags(
        text.substring(match.end, end < 0 ? text.length : end),
      );
      if (label.isNotEmpty) {
        add(
          label,
          OutlineKind.heading,
          match.start,
          depth: symbolDepth,
          detail: '<title>',
        );
      }
    } else if (landmarkTags.contains(tag)) {
      add(
        '<$tag>',
        OutlineKind.element,
        match.start,
        depth: symbolDepth,
        detail: 'Landmark',
      );
    }
  }
}

void _extractCss(
  String text,
  void Function(
    String label,
    OutlineKind kind,
    int offset, {
    int depth,
    String detail,
  }) add, {
  required int indentWidth,
}) {
  final selectorPattern = RegExp(
    r'^[ \t]*([^@\s/][^\n{}]*?)\s*\{',
    multiLine: true,
  );
  for (final match in selectorPattern.allMatches(text)) {
    final label = match.group(1)!.trim();
    if (label.isEmpty) {
      continue;
    }
    add(
      label,
      OutlineKind.selector,
      match.start,
      depth: _depthAt(text, match.start, indentWidth),
      detail: 'Selector',
    );
  }

  final atRulePattern = RegExp(
    r'^[ \t]*@([\w-]+)([^\n{]*)\{',
    multiLine: true,
  );
  for (final match in atRulePattern.allMatches(text)) {
    final name = match.group(1)!;
    final rest = (match.group(2) ?? '').trim();
    add(
      rest.isEmpty ? '@$name' : '@$name $rest',
      OutlineKind.module,
      match.start,
      depth: _depthAt(text, match.start, indentWidth),
      detail: 'At-rule',
    );
  }
}

int _depthAt(String text, int offset, int spacesPerLevel) {
  if (offset <= 0) {
    return 0;
  }
  final newline = text.lastIndexOf('\n', offset - 1);
  final lineStart = newline < 0 ? 0 : newline + 1;
  var column = 0;
  for (var index = lineStart; index < text.length; index++) {
    final char = text[index];
    if (char == ' ') {
      column++;
    } else if (char == '\t') {
      column += 4;
    } else {
      break;
    }
  }
  return column ~/ spacesPerLevel;
}

String _stripTags(String value) {
  return value
      .replaceAll(RegExp(r'<[^>]*>'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

String _stripMarkdown(String value) {
  return value
      .replaceAllMapped(
        RegExp(r'\[([^\]]*)\]\([^)]*\)'),
        (match) => match.group(1) ?? '',
      )
      .replaceAll(RegExp(r'[*_`~]'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

class _LineIndex {
  _LineIndex(String text) {
    _starts.add(0);
    for (var index = 0; index < text.length; index++) {
      if (text.codeUnitAt(index) == 0x0A) {
        _starts.add(index + 1);
      }
    }
  }

  final List<int> _starts = <int>[];

  int lineOf(int offset) {
    var low = 0;
    var high = _starts.length - 1;
    while (low <= high) {
      final mid = (low + high) >> 1;
      if (_starts[mid] <= offset) {
        low = mid + 1;
      } else {
        high = mid - 1;
      }
    }
    return high + 1;
  }
}
