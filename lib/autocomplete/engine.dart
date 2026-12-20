import '../core/project_index.dart';
import '../core/semantic_tokens.dart';
import 'models.dart';

/// Mesin autocomplete offline.
///
/// Sumber saran:
/// 1. snippet bahasa (prioritas tinggi),
/// 2. tag / atribut HTML,
/// 3. kata kunci bahasa,
/// 4. simbol yang sudah ada di dalam dokumen.
class AutocompleteEngine {
  const AutocompleteEngine();

  static final RegExp _wordCharPattern = RegExp(r'[A-Za-z0-9_\-]');
  static final RegExp _symbolPattern = RegExp(r'[A-Za-z_$][A-Za-z0-9_$]{2,}');

  /// Prefix kata yang sedang diketik, tepat sebelum [cursor].
  String prefixAt(String text, int cursor) {
    var end = cursor.clamp(0, text.length).toInt();
    var start = end;
    while (start > 0 && _wordCharPattern.hasMatch(text[start - 1])) {
      start--;
    }
    return text.substring(start, end);
  }

  /// Posisi awal prefix di dalam teks.
  int prefixStart(String text, int cursor) =>
      cursor - prefixAt(text, cursor).length;

  static final RegExp _abbreviationPattern =
      RegExp(r'[A-Za-z0-9_.#>+*\[\]={}():!-]');

  /// Apakah [cursor] berada di dalam blok `<style>` / `<script>` HTML.
  ///
  /// Di dalam blok itu isinya CSS/JS, jadi Emmet HTML tidak relevan.
  bool inHtmlRawText(String text, int cursor) {
    final before =
        text.substring(0, cursor.clamp(0, text.length).toInt()).toLowerCase();
    bool inside(String open, String close) {
      return before.lastIndexOf(open) > before.lastIndexOf(close);
    }

    return inside('<style', '</style>') || inside('<script', '</script>');
  }

  /// Singkatan Emmet tepat sebelum kursor, misalnya `!`, `div.container`,
  /// atau `ul>li*3`.
  ///
  /// Mengembalikan string kosong kalau kursor berada di dalam tag
  /// (misalnya setelah `<div`) supaya autocomplete tag tidak terganggu.
  String abbreviationAt(String text, int cursor) {
    var end = cursor.clamp(0, text.length).toInt();
    var start = end;
    while (start > 0 && _abbreviationPattern.hasMatch(text[start - 1])) {
      start--;
    }
    if (start == end) {
      return '';
    }
    if (start > 0 && text[start - 1] == '<') {
      return '';
    }
    final abbreviation = text.substring(start, end);
    return abbreviation.length > 80 ? '' : abbreviation;
  }

  /// Teks snippet yang disisipkan dengan memperhatikan konteks.
  ///
  /// Kadang pengguna sudah mengetik awalan yang sama dengan isi snippet,
  /// misalnya `<div`, `@media`, `<?php`, atau `console.lo`. Bagian yang
  /// sudah ada tidak diulang supaya hasilnya bukan `<<div>` atau
  /// `console.console.log`.
  String contextualInsert({
    required String text,
    required int prefixStart,
    required CompletionItem item,
  }) {
    var insert = item.insertText;
    if (prefixStart <= 0) {
      return insert;
    }

    final lookbackStart = prefixStart > 10 ? prefixStart - 10 : 0;
    final before = text.substring(lookbackStart, prefixStart);

    for (var length = before.length; length > 0; length--) {
      final suffix = before.substring(before.length - length);
      if (insert.startsWith(suffix)) {
        insert = insert.substring(length);
        break;
      }
    }

    return insert;
  }

  List<CompletionItem> suggest({
    required String text,
    required int cursor,
    required LanguageSpec spec,
    required String languageId,
    int limit = 10,
    ProjectIndex? index,
    String? filePath,
  }) {
    final safeCursor = cursor.clamp(0, text.length).toInt();
    final prefix = prefixAt(text, safeCursor);
    final isHtml = languageId == 'html';
    final isJsx = languageId == 'jsx' || languageId == 'tsx';
    final isCss = languageId == 'css' || languageId == 'scss';
    final isScript = isScriptLanguageId(languageId);
    final start = safeCursor - prefix.length;

    // 1) Path import: `from './uti`, `import './uti'`, `require('./uti')`.
    if (isScript && index != null) {
      final importContext = _importPathContextAt(text, safeCursor);
      if (importContext != null) {
        return _importPathSuggestions(
          index: index,
          filePath: filePath,
          languageId: languageId,
          context: importContext,
          limit: limit,
        );
      }
    }

    // 2) Selector CSS: `.kela` atau `#judu`.
    if (isCss &&
        index != null &&
        start > 0 &&
        (text[start - 1] == '.' || text[start - 1] == '#')) {
      return _cssSelectorSuggestions(
        index: index,
        prefix: prefix,
        cursor: safeCursor,
        isId: text[start - 1] == '#',
        limit: limit,
      );
    }

    // 3) Nilai class/className/id di HTML/JSX/TSX.
    if (index != null && (isHtml || isJsx)) {
      final attribute = classAttributeValueAt(text, safeCursor, languageId);
      if (attribute != null) {
        final token = classValueTypingToken(attribute, safeCursor);
        return _classAttributeSuggestions(
          index: index,
          attribute: attribute,
          token: token,
          limit: limit,
        );
      }
    }

    // 4) Akses member: `obj.`, `this.`, `console.`.
    if (isScript) {
      final receiver = _memberReceiverAt(text, safeCursor);
      if (receiver != null) {
        final memberItems = _memberSuggestions(
          index: index,
          text: text,
          cursor: safeCursor,
          receiver: receiver,
          prefix: prefix,
          languageId: languageId,
          spec: spec,
          filePath: filePath,
        );
        if (memberItems != null) {
          return memberItems.take(limit).toList(growable: false);
        }
      }
    }

    final scope = isHtml
        ? _htmlScope(text, safeCursor)
        : isJsx
            ? _jsxScope(text, safeCursor)
            : _Scope.general;
    final minPrefix =
        (isHtml || isCss || (isJsx && scope != _Scope.general)) ? 1 : 2;
    if (prefix.length < minPrefix) {
      return const <CompletionItem>[];
    }

    final lower = prefix.toLowerCase();

    // Saat mengetik selector CSS (`.kelas` atau `#id`), snippet deklarasi
    // seperti `display: flex` tidak masuk akal untuk disarankan.
    final cssSelector = isCss &&
        start > 0 &&
        (text[start - 1] == '.' || text[start - 1] == '#');

    final candidates = <String, _Candidate>{};

    void add(CompletionItem item, int baseScore) {
      final label = item.label;
      final normalized = label.toLowerCase();
      int score;
      if (normalized == lower) {
        score = baseScore + 120;
      } else if (normalized.startsWith(lower)) {
        score = baseScore +
            80 -
            (normalized.length - lower.length).clamp(0, 40).toInt();
      } else if (normalized.contains(lower)) {
        score = baseScore + 30;
      } else {
        return;
      }
      final existing = candidates[normalized];
      if (existing == null || existing.score < score) {
        candidates[normalized] = _Candidate(item, score);
      }
    }

    if (scope != _Scope.attribute) {
      // Di JSX/TSX, nama tag hanya relevan setelah `<`, bukan di kode biasa.
      if (!isJsx || scope == _Scope.tag) {
        for (final tag in spec.tags) {
          add(CompletionItem(label: tag, kind: CompletionKind.tag), 50);
        }
      }
      for (final keyword in spec.keywords) {
        add(CompletionItem(label: keyword, kind: CompletionKind.keyword), 40);
      }
    }

    if (scope != _Scope.tag) {
      for (final attribute in spec.attributes) {
        add(
          CompletionItem(label: attribute, kind: CompletionKind.attribute),
          60,
        );
      }
    }

    for (final snippet in spec.snippets) {
      if (cssSelector || (isJsx && scope == _Scope.attribute)) {
        continue;
      }
      add(snippet, 55);
    }

    // Simbol lintas file dari indeks proyek.
    if (index != null && isScript && prefix.length >= 2) {
      final currentPath = filePath == null || filePath.isEmpty
          ? null
          : normalizeIndexPath(filePath);
      for (final symbol in index.topLevelSymbols) {
        if (currentPath != null && symbol.path == currentPath) {
          continue;
        }
        add(
          CompletionItem(
            label: symbol.name,
            kind: CompletionKind.symbol,
            detail: '${symbol.path}:${symbol.line}',
          ),
          24,
        );
      }
    }

    if (prefix.length >= 2) {
      final source =
          text.length > 50000 ? text.substring(text.length - 50000) : text;
      for (final match in _symbolPattern.allMatches(source)) {
        final word = match.group(0);
        if (word == null || word == prefix) {
          continue;
        }
        add(CompletionItem(label: word, kind: CompletionKind.word), 5);
      }
    }

    final result = candidates.values.toList()
      ..sort((a, b) {
        final byScore = b.score.compareTo(a.score);
        if (byScore != 0) {
          return byScore;
        }
        return a.item.label.length.compareTo(b.item.label.length);
      });

    return result.take(limit).map((e) => e.item).toList(growable: false);
  }

  List<CompletionItem> _importPathSuggestions({
    required ProjectIndex index,
    required String? filePath,
    required String languageId,
    required _ImportPathContext context,
    required int limit,
  }) {
    final lower = context.prefix.toLowerCase();
    final currentPath = filePath == null || filePath.isEmpty
        ? null
        : normalizeIndexPath(filePath);
    final currentDir = currentPath == null ? '' : indexDirectoryOf(currentPath);
    final candidates = <String, _Candidate>{};

    for (final path in index.paths) {
      final normalized = normalizeIndexPath(path);
      if (normalized.isEmpty || normalized == currentPath) {
        continue;
      }
      final specifier = relativeImportSpecifier(
        fromPath: currentPath ?? '',
        targetPath: normalized,
        languageId: languageId,
      );
      if (specifier.isEmpty) {
        continue;
      }
      final specLower = specifier.toLowerCase();
      final int score;
      if (lower.isEmpty) {
        score = indexDirectoryOf(normalized) == currentDir ? 90 : 40;
      } else if (specLower.startsWith(lower)) {
        score = 200 - (specLower.length - lower.length).clamp(0, 80).toInt();
      } else if (specLower.contains(lower)) {
        score = 90 - (specLower.length - lower.length).clamp(0, 50).toInt();
      } else {
        continue;
      }
      final targetLanguage = semanticLanguageIdForPath(normalized);
      final languageBonus = targetLanguage == null ? 0 : 10;
      final item = CompletionItem(
        label: specifier,
        insert: specifier,
        replaceStart: context.start,
        detail: normalized,
        kind: CompletionKind.file,
      );
      final existing = candidates[specifier];
      if (existing == null || existing.score < score + languageBonus) {
        candidates[specifier] = _Candidate(item, score + languageBonus);
      }
    }

    final result = candidates.values.toList()
      ..sort((a, b) {
        final byScore = b.score.compareTo(a.score);
        if (byScore != 0) {
          return byScore;
        }
        final byLength = a.item.label.length.compareTo(b.item.label.length);
        if (byLength != 0) {
          return byLength;
        }
        return a.item.label.compareTo(b.item.label);
      });
    return result.take(limit).map((e) => e.item).toList(growable: false);
  }

  List<CompletionItem> _cssSelectorSuggestions({
    required ProjectIndex index,
    required String prefix,
    required int cursor,
    required bool isId,
    required int limit,
  }) {
    final lower = prefix.toLowerCase();
    final sources = isId ? index.idSources : index.classSources;
    final candidates = <String, _Candidate>{};
    for (final source in sources) {
      final name = source.name;
      final normalized = name.toLowerCase();
      final int score;
      if (lower.isEmpty) {
        score = source.isDefinition ? 100 : 60;
      } else if (normalized == lower) {
        score = 220;
      } else if (normalized.startsWith(lower)) {
        score = 160 - (normalized.length - lower.length).clamp(0, 50).toInt();
      } else if (normalized.contains(lower)) {
        score = 80;
      } else {
        continue;
      }
      final item = CompletionItem(
        label: name,
        insert: name,
        replaceStart: cursor - prefix.length,
        detail: source.path.isEmpty ? null : source.path,
        kind: CompletionKind.selector,
      );
      final existing = candidates[name];
      if (existing == null || existing.score < score) {
        candidates[name] = _Candidate(item, score);
      }
    }
    final result = candidates.values.toList()
      ..sort((a, b) {
        final byScore = b.score.compareTo(a.score);
        if (byScore != 0) {
          return byScore;
        }
        return a.item.label.compareTo(b.item.label);
      });
    return result.take(limit).map((e) => e.item).toList(growable: false);
  }

  List<CompletionItem> _classAttributeSuggestions({
    required ProjectIndex index,
    required AttributeValueContext attribute,
    required TextToken token,
    required int limit,
  }) {
    final isId = attribute.attribute == 'id';
    final lower = token.text.toLowerCase();
    final sources = isId ? index.idSources : index.classSources;
    final candidates = <String, _Candidate>{};
    for (final source in sources) {
      final name = source.name;
      final normalized = name.toLowerCase();
      final int score;
      if (lower.isEmpty) {
        score = source.isDefinition ? 100 : 60;
      } else if (normalized == lower) {
        score = 220;
      } else if (normalized.startsWith(lower)) {
        score = 160 - (normalized.length - lower.length).clamp(0, 50).toInt();
      } else if (normalized.contains(lower)) {
        score = 80;
      } else {
        continue;
      }
      final item = CompletionItem(
        label: name,
        insert: name,
        replaceStart: token.start,
        detail: source.path.isEmpty ? null : source.path,
        kind: CompletionKind.selector,
      );
      final existing = candidates[name];
      if (existing == null || existing.score < score) {
        candidates[name] = _Candidate(item, score);
      }
    }
    final result = candidates.values.toList()
      ..sort((a, b) {
        final byScore = b.score.compareTo(a.score);
        if (byScore != 0) {
          return byScore;
        }
        return a.item.label.compareTo(b.item.label);
      });
    return result.take(limit).map((e) => e.item).toList(growable: false);
  }

  String? _memberReceiverAt(String text, int cursor) {
    final prefix = prefixAt(text, cursor);
    final start = cursor - prefix.length;
    var dot = start - 1;
    while (dot >= 0 && _isWhitespace(text.codeUnitAt(dot))) {
      dot--;
    }
    if (dot < 0 || text[dot] != '.') {
      return null;
    }
    if (dot > 0 && text[dot - 1] == '.') {
      return null;
    }
    var end = dot;
    while (end > 0 && _isWhitespace(text.codeUnitAt(end - 1))) {
      end--;
    }
    if (end > 0 && text[end - 1] == '?') {
      end--;
      while (end > 0 && _isWhitespace(text.codeUnitAt(end - 1))) {
        end--;
      }
    }
    var begin = end;
    while (begin > 0) {
      final code = text.codeUnitAt(begin - 1);
      final isPart = (code >= 65 && code <= 90) ||
          (code >= 97 && code <= 122) ||
          (code >= 48 && code <= 57) ||
          code == 95 ||
          code == 36;
      if (!isPart) {
        break;
      }
      begin--;
    }
    if (begin >= end) {
      return null;
    }
    final first = text.codeUnitAt(begin);
    final validStart = (first >= 65 && first <= 90) ||
        (first >= 97 && first <= 122) ||
        first == 95 ||
        first == 36;
    if (!validStart) {
      return null;
    }
    return text.substring(begin, end);
  }

  List<CompletionItem>? _memberSuggestions({
    required ProjectIndex? index,
    required String text,
    required int cursor,
    required String receiver,
    required String prefix,
    required String languageId,
    required LanguageSpec spec,
    required String? filePath,
  }) {
    final currentPath = filePath == null || filePath.isEmpty
        ? null
        : normalizeIndexPath(filePath);
    final local = indexSourceFile(
      path: currentPath ?? '<current>',
      languageId: languageId,
      text: text,
    );
    final items = <String, CompletionItem>{};
    final replaceStart = cursor - prefix.length;
    var known = false;

    void addSymbol(IndexedSymbol symbol) {
      if (symbol.name.isEmpty) {
        return;
      }
      items.putIfAbsent(
        symbol.name,
        () => CompletionItem(
          label: symbol.name,
          insert: symbol.name,
          replaceStart: replaceStart,
          detail: '${symbol.path}:${symbol.line}',
          kind: CompletionKind.property,
        ),
      );
    }

    void addName(String name) {
      if (name.isEmpty) {
        return;
      }
      items.putIfAbsent(
        name,
        () => CompletionItem(
          label: name,
          insert: name,
          replaceStart: replaceStart,
          kind: CompletionKind.property,
        ),
      );
    }

    void addMembers(String owner) {
      final localMembers = local.membersOf(owner);
      if (localMembers.isNotEmpty) {
        known = true;
        for (final symbol in localMembers) {
          addSymbol(symbol);
        }
      }
      if (local.topLevelNamed(owner) != null) {
        known = true;
      }
      final projectIndex = index;
      if (projectIndex == null) {
        return;
      }
      final projectMembers = projectIndex.membersOf(owner);
      if (projectMembers.isNotEmpty) {
        known = true;
        for (final symbol in projectMembers) {
          addSymbol(symbol);
        }
      }
      final definitions = projectIndex.topLevelDefinitionsNamed(owner);
      if (definitions.isNotEmpty) {
        known = true;
      }
      for (final definition in definitions) {
        final file = projectIndex.file(definition.path);
        final members = file?.membersOf(owner) ?? const <IndexedSymbol>[];
        for (final symbol in members) {
          addSymbol(symbol);
        }
      }
    }

    if (receiver == 'this' || receiver == 'super') {
      final range = local.classRangeAt(cursor);
      if (range != null) {
        addMembers(range.name);
      }
    } else {
      addMembers(receiver);

      final inferredType = local.typedVariables[receiver];
      if (inferredType != null) {
        addMembers(inferredType);
      }

      final binding = local.importNamed(receiver);
      final projectIndex = index;
      if (binding != null && projectIndex != null) {
        final resolved = resolveImportSpecifier(
          fromPath: currentPath ?? '',
          specifier: binding.specifier,
          availablePaths: projectIndex.paths,
        );
        if (resolved != null) {
          final target = projectIndex.file(resolved);
          if (target != null) {
            known = true;
            if (binding.isNamespace) {
              for (final symbol in target.topLevelSymbols) {
                addSymbol(symbol);
              }
              final defaultSymbol = target.defaultExportSymbol();
              if (defaultSymbol != null) {
                addSymbol(defaultSymbol);
              }
            } else {
              final importedName = binding.isDefault
                  ? target.defaultExportName
                  : binding.importedName;
              if (importedName != null) {
                final members = target.membersOf(importedName);
                for (final symbol in members) {
                  addSymbol(symbol);
                }
                if (members.isEmpty) {
                  final direct = target.topLevelNamed(importedName);
                  if (direct != null) {
                    addSymbol(direct);
                  }
                }
              }
            }
          }
        }
      }
    }

    final builtins = _builtinMembers[receiver];
    if (builtins != null) {
      known = true;
      for (final name in builtins) {
        addName(name);
      }
    }

    if (!known) {
      return null;
    }

    // Snippet yang punya nama sama dengan member tetap dipakai supaya
    // `console.lo` menghasilkan `console.log();`, bukan hanya `log`.
    final lower = prefix.toLowerCase();
    for (final snippet in spec.snippets) {
      if (!items.containsKey(snippet.label)) {
        continue;
      }
      if (lower.isNotEmpty && !snippet.label.toLowerCase().startsWith(lower)) {
        continue;
      }
      items[snippet.label] = CompletionItem(
        label: snippet.label,
        insert: snippet.insertText,
        replaceStart: replaceStart,
        detail: snippet.detail,
        kind: CompletionKind.snippet,
      );
    }

    final candidates = <_Candidate>[];
    for (final item in items.values) {
      final normalized = item.label.toLowerCase();
      final int score;
      if (lower.isEmpty) {
        score = item.kind == CompletionKind.snippet ? 120 : 100;
      } else if (normalized == lower) {
        score = 240;
      } else if (normalized.startsWith(lower)) {
        score = 180 - (normalized.length - lower.length).clamp(0, 60).toInt();
      } else if (normalized.contains(lower)) {
        score = 80;
      } else {
        continue;
      }
      candidates.add(
        _Candidate(
          item,
          item.kind == CompletionKind.snippet ? score + 20 : score,
        ),
      );
    }
    candidates.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) {
        return byScore;
      }
      final byLength = a.item.label.length.compareTo(b.item.label.length);
      if (byLength != 0) {
        return byLength;
      }
      return a.item.label.compareTo(b.item.label);
    });
    return candidates
        .map((candidate) => candidate.item)
        .toList(growable: false);
  }

  _ImportPathContext? _importPathContextAt(String text, int cursor) {
    final before = text.substring(0, cursor.clamp(0, text.length).toInt());
    final windowStart = before.length > 1200 ? before.length - 1200 : 0;
    final window = before.substring(windowStart);
    final pattern = RegExp(
      r'''(?:^|[^\w$])(?:from|import|require\s*\()\s*(['"])([^'"]*)$''',
      multiLine: true,
    );
    final matches = pattern.allMatches(window).toList(growable: false);
    if (matches.isEmpty) {
      return null;
    }
    final match = matches.last;
    final prefix = match.group(2) ?? '';
    return _ImportPathContext(
      prefix: prefix,
      start: windowStart + match.end - prefix.length,
    );
  }

  static bool _isWhitespace(int code) =>
      code == 32 || code == 9 || code == 10 || code == 13;

  _Scope _htmlScope(String text, int cursor) {
    final open = text.lastIndexOf('<', cursor - 1);
    if (open < 0) {
      return _Scope.general;
    }
    final close = text.lastIndexOf('>', cursor - 1);
    if (close > open) {
      return _Scope.general;
    }
    final segment = text.substring(open + 1, cursor);
    if (segment.contains(' ') || segment.contains('\n')) {
      return _Scope.attribute;
    }
    return _Scope.tag;
  }

  _Scope _jsxScope(String text, int cursor) {
    final end = cursor.clamp(0, text.length).toInt();
    final open = text.lastIndexOf('<', end - 1);
    if (open < 0 || !_looksLikeJsxOpen(text, open)) {
      return _Scope.general;
    }

    var index = open + 1;
    if (index < end && text[index] == '/') {
      index++;
    }
    final nameStart = index;
    while (index < end && _isJsxNameChar(text[index])) {
      index++;
    }
    if (index == nameStart) {
      return index == end ? _Scope.tag : _Scope.general;
    }

    var quote = '';
    var braceDepth = 0;
    var sawAttributeSpace = false;
    for (; index < end; index++) {
      final char = text[index];
      if (quote.isNotEmpty) {
        if (char == r'\') {
          index++;
        } else if (char == quote) {
          quote = '';
        }
        continue;
      }
      if (char == '"' || char == "'") {
        quote = char;
        continue;
      }
      if (braceDepth > 0) {
        if (char == '{') {
          braceDepth++;
        } else if (char == '}') {
          braceDepth--;
        }
        continue;
      }
      if (char == '{') {
        braceDepth = 1;
        continue;
      }
      if (char == '>') {
        return _Scope.general;
      }
      if (char == ' ' || char == '\t' || char == '\n' || char == '\r') {
        sawAttributeSpace = true;
      }
    }

    // Kursor di dalam string atau ekspresi atribut bukan tempat tag/atribut
    // JSX disarankan.
    if (quote.isNotEmpty || braceDepth > 0) {
      return _Scope.general;
    }
    return sawAttributeSpace ? _Scope.attribute : _Scope.tag;
  }

  bool _looksLikeJsxOpen(String text, int open) {
    final nextIndex = open + 1;
    if (nextIndex >= text.length) {
      return false;
    }
    var next = text[nextIndex];
    if (next == '/') {
      if (nextIndex + 1 >= text.length) {
        return true;
      }
      next = text[nextIndex + 1];
    }
    if (next != '>' && !_isJsxNameStart(next)) {
      return false;
    }
    if (open == 0) {
      return true;
    }
    final previous = text[open - 1];
    if (previous == ' ' ||
        previous == '\t' ||
        previous == '\n' ||
        previous == '\r') {
      return true;
    }
    return '=([{,;:?&|!+-*%~>'.contains(previous);
  }

  bool _isJsxNameStart(String char) {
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
    if (_isJsxNameStart(char)) {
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
}

class _ImportPathContext {
  const _ImportPathContext({required this.prefix, required this.start});

  final String prefix;
  final int start;
}

const Map<String, List<String>> _builtinMembers = <String, List<String>>{
  'console': <String>[
    'log',
    'warn',
    'error',
    'info',
    'debug',
    'table',
    'time',
    'timeEnd',
    'trace',
    'assert',
    'count',
    'group',
    'groupEnd',
    'dir',
    'clear',
  ],
  'document': <String>[
    'getElementById',
    'querySelector',
    'querySelectorAll',
    'createElement',
    'createTextNode',
    'createDocumentFragment',
    'body',
    'head',
    'documentElement',
    'addEventListener',
    'removeEventListener',
    'write',
    'title',
    'cookie',
    'location',
    'readyState',
    'getElementsByClassName',
    'getElementsByTagName',
    'append',
    'execCommand',
    'activeElement',
    'hidden',
    'visibilityState',
  ],
  'window': <String>[
    'addEventListener',
    'removeEventListener',
    'setTimeout',
    'clearTimeout',
    'setInterval',
    'clearInterval',
    'requestAnimationFrame',
    'cancelAnimationFrame',
    'fetch',
    'alert',
    'confirm',
    'prompt',
    'location',
    'history',
    'localStorage',
    'sessionStorage',
    'document',
    'navigator',
    'innerWidth',
    'innerHeight',
    'scrollTo',
    'scrollBy',
    'open',
    'close',
    'focus',
    'blur',
    'matchMedia',
    'getComputedStyle',
    'postMessage',
    'devicePixelRatio',
    'console',
    'performance',
  ],
  'Math': <String>[
    'abs',
    'ceil',
    'floor',
    'round',
    'max',
    'min',
    'pow',
    'sqrt',
    'random',
    'trunc',
    'sign',
    'log',
    'log2',
    'log10',
    'exp',
    'sin',
    'cos',
    'tan',
    'atan',
    'atan2',
    'hypot',
    'cbrt',
    'clz32',
    'fround',
    'imul',
    'PI',
    'E',
    'LN2',
    'LN10',
    'SQRT2',
  ],
  'JSON': <String>['parse', 'stringify'],
  'Object': <String>[
    'keys',
    'values',
    'entries',
    'assign',
    'freeze',
    'seal',
    'create',
    'defineProperty',
    'defineProperties',
    'getOwnPropertyNames',
    'getPrototypeOf',
    'setPrototypeOf',
    'hasOwn',
    'fromEntries',
    'is',
    'isExtensible',
    'isFrozen',
    'isSealed',
    'preventExtensions',
  ],
  'Array': <String>[
    'isArray',
    'from',
    'of',
    'length',
    'push',
    'pop',
    'shift',
    'unshift',
    'slice',
    'splice',
    'concat',
    'join',
    'map',
    'filter',
    'reduce',
    'reduceRight',
    'forEach',
    'find',
    'findIndex',
    'findLast',
    'findLastIndex',
    'some',
    'every',
    'includes',
    'indexOf',
    'lastIndexOf',
    'sort',
    'reverse',
    'flat',
    'flatMap',
    'fill',
    'copyWithin',
    'at',
    'entries',
    'keys',
    'values',
  ],
  'String': <String>[
    'length',
    'charAt',
    'charCodeAt',
    'codePointAt',
    'concat',
    'includes',
    'startsWith',
    'endsWith',
    'indexOf',
    'lastIndexOf',
    'slice',
    'substring',
    'substr',
    'split',
    'replace',
    'replaceAll',
    'toLowerCase',
    'toUpperCase',
    'trim',
    'trimStart',
    'trimEnd',
    'padStart',
    'padEnd',
    'repeat',
    'match',
    'matchAll',
    'search',
    'localeCompare',
    'normalize',
    'at',
    'toString',
    'valueOf',
  ],
  'Number': <String>[
    'isFinite',
    'isInteger',
    'isNaN',
    'isSafeInteger',
    'parseFloat',
    'parseInt',
    'MAX_SAFE_INTEGER',
    'MIN_SAFE_INTEGER',
    'MAX_VALUE',
    'MIN_VALUE',
    'EPSILON',
    'POSITIVE_INFINITY',
    'NEGATIVE_INFINITY',
    'NaN',
    'toFixed',
    'toPrecision',
    'toString',
    'valueOf',
  ],
  'Promise': <String>[
    'resolve',
    'reject',
    'all',
    'allSettled',
    'any',
    'race',
    'then',
    'catch',
    'finally',
  ],
  'localStorage': <String>[
    'getItem',
    'setItem',
    'removeItem',
    'clear',
    'key',
    'length',
  ],
  'sessionStorage': <String>[
    'getItem',
    'setItem',
    'removeItem',
    'clear',
    'key',
    'length',
  ],
  'navigator': <String>[
    'userAgent',
    'language',
    'languages',
    'platform',
    'clipboard',
    'geolocation',
    'onLine',
    'mediaDevices',
    'serviceWorker',
    'share',
    'vibrate',
    'connection',
    'cookieEnabled',
    'hardwareConcurrency',
  ],
  'location': <String>[
    'href',
    'protocol',
    'host',
    'hostname',
    'port',
    'pathname',
    'search',
    'hash',
    'origin',
    'assign',
    'replace',
    'reload',
    'toString',
  ],
  'history': <String>[
    'pushState',
    'replaceState',
    'back',
    'forward',
    'go',
    'length',
    'state',
  ],
  'performance': <String>[
    'now',
    'mark',
    'measure',
    'getEntriesByName',
    'getEntriesByType',
    'clearMarks',
    'clearMeasures',
    'timeOrigin',
  ],
  'Date': <String>[
    'now',
    'parse',
    'UTC',
    'getTime',
    'getFullYear',
    'getMonth',
    'getDate',
    'getDay',
    'getHours',
    'getMinutes',
    'getSeconds',
    'getMilliseconds',
    'getTimezoneOffset',
    'setTime',
    'setFullYear',
    'toISOString',
    'toJSON',
    'toLocaleDateString',
    'toLocaleTimeString',
    'toString',
    'valueOf',
  ],
  'RegExp': <String>[
    'test',
    'exec',
    'source',
    'flags',
    'global',
    'ignoreCase',
    'multiline',
    'sticky',
    'unicode',
    'lastIndex',
  ],
  'Map': <String>[
    'set',
    'get',
    'has',
    'delete',
    'clear',
    'forEach',
    'entries',
    'keys',
    'values',
    'size',
  ],
  'Set': <String>[
    'add',
    'has',
    'delete',
    'clear',
    'forEach',
    'entries',
    'keys',
    'values',
    'size',
  ],
  'WeakMap': <String>['set', 'get', 'has', 'delete'],
  'WeakSet': <String>['add', 'has', 'delete'],
  'process': <String>[
    'env',
    'argv',
    'cwd',
    'exit',
    'nextTick',
    'platform',
    'version',
    'versions',
    'stdout',
    'stderr',
    'stdin',
    'on',
    'once',
    'off',
    'emit',
    'pid',
    'uptime',
    'memoryUsage',
  ],
  'module': <String>[
    'exports',
    'id',
    'filename',
    'loaded',
    'parent',
    'children',
    'paths',
    'require',
  ],
  'globalThis': <String>[
    'console',
    'document',
    'window',
    'setTimeout',
    'clearTimeout',
    'setInterval',
    'clearInterval',
    'fetch',
    'JSON',
    'Math',
    'Object',
    'Array',
    'String',
    'Number',
    'Promise',
    'Date',
    'RegExp',
    'Map',
    'Set',
    'parseInt',
    'parseFloat',
    'isNaN',
    'isFinite',
    'encodeURIComponent',
    'decodeURIComponent',
  ],
};

enum _Scope { general, tag, attribute }

class _Candidate {
  _Candidate(this.item, this.score);

  final CompletionItem item;
  final int score;
}
