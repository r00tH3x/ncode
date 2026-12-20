/// Resolver go-to-definition offline di atas [ProjectIndex].
library;

import 'project_index.dart';
import 'semantic_tokens.dart';

/// Lokasi definisi yang bisa dilompati.
class DefinitionTarget {
  const DefinitionTarget({
    required this.path,
    required this.offset,
    required this.line,
    required this.column,
    required this.name,
    required this.isCurrentFile,
    this.kind,
  });

  /// Path relatif proyek; kosong kalau definisi di file aktif di luar proyek.
  final String path;

  final int offset;
  final int line;
  final int column;
  final String name;
  final bool isCurrentFile;
  final SymbolKind? kind;
}

/// Mencari definisi simbol di posisi [cursor] pada [text].
DefinitionTarget? resolveDefinition({
  required ProjectIndex index,
  required String languageId,
  required String text,
  required int cursor,
  String? currentPath,
}) {
  final safeCursor = cursor.clamp(0, text.length).toInt();
  final current = currentPath == null || currentPath.isEmpty
      ? null
      : normalizeIndexPath(currentPath);

  // Atribut class/className/id di HTML/JSX/TSX → definisi CSS.
  if (languageId == 'html' || languageId == 'jsx' || languageId == 'tsx') {
    final attr = classAttributeValueAt(text, safeCursor, languageId);
    if (attr != null) {
      final token = identifierTokenAt(
        text,
        safeCursor,
        allowHyphen: true,
      );
      if (token == null) {
        return null;
      }
      return _resolveCssToken(
        index,
        currentPath: current,
        currentLanguage: languageId,
        text: text,
        token: token.text,
        isId: attr.attribute == 'id',
      );
    }
  }

  if (languageId == 'css' || languageId == 'scss') {
    final token = identifierTokenAt(text, safeCursor, allowHyphen: true);
    if (token == null) {
      return null;
    }
    var before = token.start - 1;
    while (before >= 0 && _isWhitespace(text.codeUnitAt(before))) {
      before--;
    }
    if (before < 0) {
      return null;
    }
    final marker = text[before];
    if (marker != '.' && marker != '#') {
      return null;
    }
    return _resolveCssToken(
      index,
      currentPath: current,
      currentLanguage: languageId,
      text: text,
      token: token.text,
      isId: marker == '#',
    );
  }

  if (!isScriptLanguageId(languageId)) {
    return null;
  }

  final token = identifierTokenAt(text, safeCursor);
  if (token == null) {
    return null;
  }

  final localIndex = indexSourceFile(
    path: current ?? '<current>',
    languageId: languageId,
    text: text,
  );

  final memberDot = _memberDotBefore(text, token.start);
  if (memberDot != null) {
    final receiver = _receiverBefore(text, memberDot);
    if (receiver == null) {
      return null;
    }
    return _resolveMember(
      index: index,
      localIndex: localIndex,
      currentPath: current,
      text: text,
      cursor: safeCursor,
      receiver: receiver,
      member: token.text,
    );
  }

  // 1) Deklarasi top-level / lokal (variabel, fungsi, parameter, kelas).
  final topLevelOffsets = <int>[];
  for (final symbol in localIndex.symbols) {
    if (symbol.container == null &&
        !symbol.isCss &&
        symbol.name == token.text) {
      topLevelOffsets.add(symbol.offset);
    }
  }
  final localOffsets = <int>[
    ...topLevelOffsets,
    ..._localDeclarationOffsets(text, token.text),
  ];
  if (localOffsets.isNotEmpty) {
    final chosen = _nearestOffset(localOffsets, safeCursor);
    return _localTarget(
      text,
      chosen,
      token.text,
      _kindAtOffset(localIndex, chosen),
    );
  }

  // 2) Import lokal.
  final binding = localIndex.importNamed(token.text);
  if (binding != null) {
    final target = _resolveImportBinding(
      index: index,
      binding: binding,
      currentPath: current,
    );
    if (target != null) {
      return target;
    }
    return null;
  }

  // 3) Member di file yang sama (mis. memanggil method tanpa `this.`).
  final memberOffsets = <int>[];
  for (final symbol in localIndex.symbols) {
    if (symbol.container != null &&
        !symbol.isCss &&
        symbol.name == token.text) {
      memberOffsets.add(symbol.offset);
    }
  }
  if (memberOffsets.isNotEmpty) {
    final chosen = _nearestOffset(memberOffsets, safeCursor);
    return _localTarget(
      text,
      chosen,
      token.text,
      _kindAtOffset(localIndex, chosen),
    );
  }

  // 4) Definisi lintas file.
  final projectDefinitions = index
      .topLevelDefinitionsNamed(token.text)
      .where(
        (symbol) =>
            !symbol.isCss && (current == null || symbol.path != current),
      )
      .toList();
  if (projectDefinitions.isNotEmpty) {
    projectDefinitions.sort((a, b) {
      final rank = _externalRank(b).compareTo(_externalRank(a));
      if (rank != 0) {
        return rank;
      }
      final sameDir = _sameDirectoryRank(b, current)
          .compareTo(_sameDirectoryRank(a, current));
      if (sameDir != 0) {
        return sameDir;
      }
      final pathCompare = a.path.compareTo(b.path);
      if (pathCompare != 0) {
        return pathCompare;
      }
      return a.offset.compareTo(b.offset);
    });
    return _indexTarget(projectDefinitions.first, current);
  }

  return null;
}

/// Token yang akan dicari definisinya (untuk pesan UI).
TextToken? definitionTokenAt({
  required String text,
  required int cursor,
  required String languageId,
}) {
  final safeCursor = cursor.clamp(0, text.length).toInt();
  if (languageId == 'html' || languageId == 'jsx' || languageId == 'tsx') {
    final attr = classAttributeValueAt(text, safeCursor, languageId);
    if (attr != null) {
      return identifierTokenAt(text, safeCursor, allowHyphen: true);
    }
  }
  if (languageId == 'css' || languageId == 'scss') {
    return identifierTokenAt(text, safeCursor, allowHyphen: true);
  }
  if (!isScriptLanguageId(languageId)) {
    return null;
  }
  return identifierTokenAt(text, safeCursor);
}

DefinitionTarget? _resolveCssToken(
  ProjectIndex index, {
  required String? currentPath,
  required String currentLanguage,
  required String text,
  required String token,
  required bool isId,
}) {
  if (token.isEmpty) {
    return null;
  }
  final isCurrentCss = currentLanguage == 'css' || currentLanguage == 'scss';
  if (isCurrentCss) {
    final localOffset = _cssDefinitionOffset(text, token, isId);
    if (localOffset != null) {
      return _localTarget(
        text,
        localOffset,
        token,
        isId ? SymbolKind.cssId : SymbolKind.cssClass,
      );
    }
  }
  final definition =
      isId ? index.cssIdDefinition(token) : index.cssClassDefinition(token);
  if (definition == null) {
    return null;
  }
  if (currentPath != null &&
      normalizeIndexPath(definition.path) == currentPath) {
    final localOffset = _cssDefinitionOffset(text, token, isId);
    if (localOffset != null) {
      return _localTarget(
        text,
        localOffset,
        token,
        isId ? SymbolKind.cssId : SymbolKind.cssClass,
      );
    }
  }
  return _indexTarget(definition, currentPath);
}

int? _cssDefinitionOffset(String text, String token, bool isId) {
  final marker = isId ? '#' : r'\.';
  final pattern = RegExp(
    '(?<![\\w-])$marker${RegExp.escape(token)}(?![\\w-])',
  );
  final match = pattern.firstMatch(text);
  if (match == null) {
    return null;
  }
  return match.start + 1;
}

DefinitionTarget? _resolveImportBinding({
  required ProjectIndex index,
  required ImportBinding binding,
  required String? currentPath,
}) {
  final resolved = resolveImportSpecifier(
    fromPath: currentPath ?? '',
    specifier: binding.specifier,
    availablePaths: index.paths,
  );
  if (resolved == null) {
    return null;
  }
  final normalizedTarget = normalizeIndexPath(resolved);
  final isCurrent = currentPath != null && normalizedTarget == currentPath;
  final targetFile = index.file(normalizedTarget);
  if (targetFile == null) {
    // File ada di proyek tetapi tidak diindeks semantik (mis. JSON/CSS).
    return DefinitionTarget(
      path: normalizedTarget,
      offset: 0,
      line: 1,
      column: 1,
      name: binding.localName,
      isCurrentFile: isCurrent,
    );
  }
  if (binding.isNamespace) {
    return DefinitionTarget(
      path: normalizedTarget,
      offset: 0,
      line: 1,
      column: 1,
      name: binding.localName,
      isCurrentFile: isCurrent,
    );
  }
  final IndexedSymbol? symbol;
  if (binding.isDefault || binding.importedName == 'default') {
    symbol = targetFile.defaultExportSymbol();
  } else {
    symbol =
        targetFile.topLevelNamed(binding.importedName ?? binding.localName);
  }
  if (symbol == null) {
    return DefinitionTarget(
      path: normalizedTarget,
      offset: 0,
      line: 1,
      column: 1,
      name: binding.localName,
      isCurrentFile: isCurrent,
    );
  }
  return _indexTarget(symbol, currentPath);
}

DefinitionTarget? _resolveMember({
  required ProjectIndex index,
  required FileIndex localIndex,
  required String? currentPath,
  required String text,
  required int cursor,
  required String receiver,
  required String member,
}) {
  DefinitionTarget? fromOwner(String owner) {
    final local = localIndex.memberNamed(owner, member);
    if (local != null) {
      return _localTarget(text, local.offset, local.name, local.kind);
    }
    // Cari class/object pemilik di file proyek lain.
    for (final definition in index.topLevelDefinitionsNamed(owner)) {
      final file = index.file(definition.path);
      final found = file?.memberNamed(owner, member);
      if (found != null) {
        return _indexTarget(found, currentPath);
      }
    }
    for (final found in index.membersOf(owner)) {
      if (found.name == member) {
        return _indexTarget(found, currentPath);
      }
    }
    return null;
  }

  if (receiver == 'this' || receiver == 'super') {
    final range = localIndex.classRangeAt(cursor);
    if (range != null) {
      return fromOwner(range.name);
    }
    return null;
  }

  final binding = localIndex.importNamed(receiver);
  if (binding != null) {
    final resolved = resolveImportSpecifier(
      fromPath: currentPath ?? '',
      specifier: binding.specifier,
      availablePaths: index.paths,
    );
    if (resolved != null) {
      final targetFile = index.file(normalizeIndexPath(resolved));
      if (targetFile != null) {
        if (binding.isNamespace) {
          final direct = targetFile.topLevelNamed(member);
          if (direct != null) {
            return _indexTarget(direct, currentPath);
          }
        } else {
          final imported = binding.isDefault
              ? targetFile.defaultExportName
              : binding.importedName;
          if (imported != null) {
            final memberInFile = targetFile.memberNamed(imported, member);
            if (memberInFile != null) {
              return _indexTarget(memberInFile, currentPath);
            }
          }
        }
      }
    }
    // Tetap coba inferensi tipe lokal kalau ada.
  }

  final inferredType = localIndex.typedVariables[receiver];
  if (inferredType != null) {
    final fromType = fromOwner(inferredType);
    if (fromType != null) {
      return fromType;
    }
  }
  return fromOwner(receiver);
}

int? _memberDotBefore(String text, int tokenStart) {
  var index = tokenStart - 1;
  while (index >= 0 && _isWhitespace(text.codeUnitAt(index))) {
    index--;
  }
  if (index < 0 || text[index] != '.') {
    return null;
  }
  // `...args` bukan akses member.
  if (index > 0 && text[index - 1] == '.') {
    return null;
  }
  return index;
}

String? _receiverBefore(String text, int dotIndex) {
  var end = dotIndex;
  while (end > 0 && _isWhitespace(text.codeUnitAt(end - 1))) {
    end--;
  }
  // Optional chaining `obj?.prop`.
  if (end > 0 && text[end - 1] == '?') {
    end--;
    while (end > 0 && _isWhitespace(text.codeUnitAt(end - 1))) {
      end--;
    }
  }
  var start = end;
  while (start > 0) {
    final code = text.codeUnitAt(start - 1);
    final isPart = (code >= 65 && code <= 90) ||
        (code >= 97 && code <= 122) ||
        (code >= 48 && code <= 57) ||
        code == 95 ||
        code == 36;
    if (!isPart) {
      break;
    }
    start--;
  }
  if (start >= end) {
    return null;
  }
  final first = text.codeUnitAt(start);
  final validStart = (first >= 65 && first <= 90) ||
      (first >= 97 && first <= 122) ||
      first == 95 ||
      first == 36;
  if (!validStart) {
    return null;
  }
  return text.substring(start, end);
}

int _nearestOffset(List<int> offsets, int cursor) {
  final sorted = offsets.toSet().toList()..sort();
  var chosen = sorted.first;
  for (final offset in sorted) {
    if (offset <= cursor) {
      chosen = offset;
    } else {
      break;
    }
  }
  return chosen;
}

List<int> _localDeclarationOffsets(String text, String name) {
  final masked = maskJavaScriptForSearch(text);
  final escaped = RegExp.escape(name);
  final offsets = <int>{};

  final declarationPatterns = <RegExp>[
    RegExp('\\b(?:const|let|var)\\s+($escaped)\\b'),
    RegExp('\\b(?:async\\s+)?function\\s*\\*?\\s*($escaped)\\b'),
    RegExp('\\bclass\\s+($escaped)\\b'),
    RegExp('\\b(?:interface|type|enum)\\s+($escaped)\\b'),
    RegExp('\\bcatch\\s*\\(\\s*($escaped)\\b'),
  ];
  for (final pattern in declarationPatterns) {
    for (final match in pattern.allMatches(masked)) {
      offsets.add(match.end - name.length);
    }
  }

  // Parameter fungsi/arrow/method: `(user: User, item)`.
  final paramLists = RegExp(r'\(([^()]*)\)\s*(?::[^={;]+)?\s*(?:=>|\{)');
  final escapedWord = RegExp('(?<![:\\w\$.])$escaped\\b');
  for (final match in paramLists.allMatches(masked)) {
    // Lewati daftar kurung milik kontrol alur, mis. `if (foo) {`.
    final lineStart = masked.lastIndexOf('\n', match.start - 1) + 1;
    final beforeParen = masked.substring(lineStart, match.start);
    final headWord = RegExp(r'([A-Za-z_$][\w$]*)\s*$').firstMatch(beforeParen);
    if (headWord != null &&
        const <String>{
          'if',
          'for',
          'while',
          'switch',
          'catch',
          'with',
        }.contains(headWord.group(1))) {
      continue;
    }
    final inner = match.group(1) ?? '';
    final innerStart = match.start + match.group(0)!.indexOf('(') + 1;
    for (final candidate in escapedWord.allMatches(inner)) {
      var before = candidate.start - 1;
      while (before >= 0 && _isWhitespace(inner.codeUnitAt(before))) {
        before--;
      }
      // `x: Nama` adalah tipe, bukan nama parameter.
      if (before >= 0 && inner[before] == ':') {
        continue;
      }
      offsets.add(innerStart + candidate.start);
    }
  }
  return offsets.toList(growable: false);
}

DefinitionTarget _localTarget(
  String text,
  int offset,
  String name,
  SymbolKind? kind,
) {
  final safe = offset.clamp(0, text.length).toInt();
  final position = lineColumnAtOffset(text, safe);
  return DefinitionTarget(
    path: '',
    offset: safe,
    line: position.line,
    column: position.column,
    name: name,
    isCurrentFile: true,
    kind: kind,
  );
}

DefinitionTarget _indexTarget(IndexedSymbol symbol, String? currentPath) {
  return DefinitionTarget(
    path: symbol.path,
    offset: symbol.offset,
    line: symbol.line,
    column: symbol.column,
    name: symbol.name,
    isCurrentFile:
        currentPath != null && normalizeIndexPath(symbol.path) == currentPath,
    kind: symbol.kind,
  );
}

SymbolKind? _kindAtOffset(FileIndex index, int offset) {
  for (final symbol in index.symbols) {
    if (symbol.offset == offset) {
      return symbol.kind;
    }
  }
  return null;
}

int _externalRank(IndexedSymbol symbol) {
  var rank = 0;
  if (symbol.exported) {
    rank += 20;
  }
  switch (symbol.kind) {
    case SymbolKind.classType:
      rank += 8;
    case SymbolKind.function:
      rank += 6;
    case SymbolKind.variable:
      rank += 2;
    case SymbolKind.method:
    case SymbolKind.property:
    case SymbolKind.cssClass:
    case SymbolKind.cssId:
      break;
  }
  return rank;
}

int _sameDirectoryRank(IndexedSymbol symbol, String? currentPath) {
  if (currentPath == null) {
    return 0;
  }
  return indexDirectoryOf(symbol.path) == indexDirectoryOf(currentPath) ? 1 : 0;
}

bool _isWhitespace(int code) =>
    code == 32 || code == 9 || code == 10 || code == 13;
