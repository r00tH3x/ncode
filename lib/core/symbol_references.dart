/// Pencarian referensi dan rename simbol offline di atas [ProjectIndex].
///
/// Heuristik murni Dart: mengenali identifier script (JS/TS/JSX/TSX) di luar
/// komentar/string, serta class/id CSS di selector CSS dan atribut
/// `class`/`className`/`id` HTML/JSX. Bukan type checker, tetapi konsisten
/// dengan indeks proyek yang dipakai autocomplete dan ke definisi.
library;

import 'project_index.dart';
import 'semantic_tokens.dart';

/// Penanda path semu untuk dokumen aktif yang belum/tidak ada di indeks.
const String kCurrentFileReferencePath = '<current>';

/// Jenis simbol yang bisa dicari referensinya.
enum ReferenceTargetKind {
  identifier,
  cssClass,
  cssId,
}

/// Simbol target di posisi kursor.
class ReferenceTarget {
  const ReferenceTarget({
    required this.name,
    required this.kind,
  });

  final String name;
  final ReferenceTargetKind kind;

  bool get isCss => kind != ReferenceTargetKind.identifier;
}

/// Satu kemunculan simbol di sebuah file.
class SymbolReference {
  const SymbolReference({
    required this.path,
    required this.offset,
    required this.length,
    required this.line,
    required this.column,
    required this.preview,
    this.isDeclaration = false,
  });

  /// Path relatif proyek, atau [kCurrentFileReferencePath].
  final String path;

  /// Offset awal nama simbol (bukan tanda `.`/`#`).
  final int offset;
  final int length;

  /// Baris & kolom 1-based.
  final int line;
  final int column;

  /// Cuplikan baris tempat kemunculan berada.
  final String preview;

  final bool isDeclaration;
}

/// Hasil pencarian referensi untuk satu simbol.
class ReferenceSearchResult {
  const ReferenceSearchResult({
    required this.target,
    required this.references,
  });

  final ReferenceTarget target;
  final List<SymbolReference> references;
}

/// Rencana rename yang siap ditulis oleh lapisan UI/service.
class RenamePlan {
  const RenamePlan({
    required this.target,
    required this.newName,
    required this.references,
    required this.updatedTexts,
  });

  final ReferenceTarget target;
  final String newName;
  final List<SymbolReference> references;

  /// Path → teks baru setelah semua kemunculan diganti.
  final Map<String, String> updatedTexts;

  int get occurrenceCount => references.length;

  int get fileCount => updatedTexts.length;
}

/// Kesalahan rename dengan [message] berupa kunci teks i18n.
class SymbolRenameException implements Exception {
  const SymbolRenameException(this.message);

  final String message;

  @override
  String toString() => message;
}

const Set<String> _jsKeywords = <String>{
  'break',
  'case',
  'catch',
  'class',
  'const',
  'continue',
  'debugger',
  'default',
  'delete',
  'do',
  'else',
  'enum',
  'export',
  'extends',
  'false',
  'finally',
  'for',
  'function',
  'if',
  'import',
  'in',
  'instanceof',
  'let',
  'new',
  'null',
  'return',
  'super',
  'switch',
  'this',
  'throw',
  'true',
  'try',
  'typeof',
  'var',
  'void',
  'while',
  'with',
  'yield',
  'await',
  'implements',
  'interface',
  'package',
  'private',
  'protected',
  'public',
  'static',
};

final RegExp _jsIdentifierPattern = RegExp(r'^[A-Za-z_$][A-Za-z0-9_$]*$');
final RegExp _cssNamePattern = RegExp(r'^-?[A-Za-z_][A-Za-z0-9_-]*$');

bool _isJsIdentChar(int code) =>
    (code >= 65 && code <= 90) ||
    (code >= 97 && code <= 122) ||
    (code >= 48 && code <= 57) ||
    code == 95 ||
    code == 36;

bool _isCssNameChar(int code) => _isJsIdentChar(code) || code == 45;

bool _isWhitespace(int code) =>
    code == 32 || code == 9 || code == 10 || code == 13;

/// Menentukan simbol target di posisi kursor pada dokumen aktif.
ReferenceTarget? referenceTargetAt({
  required String languageId,
  required String text,
  required int cursor,
}) {
  final safeCursor = cursor.clamp(0, text.length).toInt();
  if (languageId == 'html' || languageId == 'jsx' || languageId == 'tsx') {
    final attr = classAttributeValueAt(text, safeCursor, languageId);
    if (attr != null) {
      final token = identifierTokenAt(text, safeCursor, allowHyphen: true);
      if (token == null) {
        return null;
      }
      return ReferenceTarget(
        name: token.text,
        kind: attr.attribute == 'id'
            ? ReferenceTargetKind.cssId
            : ReferenceTargetKind.cssClass,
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
    return ReferenceTarget(
      name: token.text,
      kind: marker == '#'
          ? ReferenceTargetKind.cssId
          : ReferenceTargetKind.cssClass,
    );
  }
  if (!isScriptLanguageId(languageId)) {
    return null;
  }
  final token = identifierTokenAt(text, safeCursor);
  if (token == null) {
    return null;
  }
  final masked = maskJavaScriptForSearch(text);
  if (masked.substring(token.start, token.end) != token.text) {
    return null;
  }
  return ReferenceTarget(
    name: token.text,
    kind: ReferenceTargetKind.identifier,
  );
}

/// Mencari semua referensi simbol di posisi [cursor].
///
/// [overrides] berisi isi terbaru dokumen yang belum disimpan, dipetakan dari
/// path relatif proyek (atau [kCurrentFileReferencePath]) ke teksnya.
ReferenceSearchResult? findSymbolReferences({
  required ProjectIndex index,
  required String languageId,
  required String text,
  required int cursor,
  String? currentPath,
  Map<String, String> overrides = const <String, String>{},
  int maxResults = 2000,
}) {
  final target = referenceTargetAt(
    languageId: languageId,
    text: text,
    cursor: cursor,
  );
  if (target == null) {
    return null;
  }
  final files = _searchFiles(
    index: index,
    languageId: languageId,
    text: text,
    currentPath: currentPath,
    overrides: overrides,
  );
  final references = _collectReferences(files, target, maxResults);
  return ReferenceSearchResult(target: target, references: references);
}

/// Membuat rencana rename simbol di posisi [cursor].
///
/// Melempar [SymbolRenameException] bila tidak ada simbol, nama baru tidak
/// valid, sama dengan nama lama, atau sudah dipakai simbol lain.
RenamePlan buildRenamePlan({
  required ProjectIndex index,
  required String languageId,
  required String text,
  required int cursor,
  String? currentPath,
  required String newName,
  Map<String, String> overrides = const <String, String>{},
}) {
  final target = referenceTargetAt(
    languageId: languageId,
    text: text,
    cursor: cursor,
  );
  if (target == null) {
    throw const SymbolRenameException('Tidak ada simbol di posisi kursor.');
  }
  final trimmed = newName.trim();
  if (!isValidRenameName(target.kind, trimmed)) {
    throw const SymbolRenameException('Nama baru tidak valid.');
  }
  if (trimmed == target.name) {
    throw const SymbolRenameException('Nama baru sama dengan nama lama.');
  }

  final files = _searchFiles(
    index: index,
    languageId: languageId,
    text: text,
    currentPath: currentPath,
    overrides: overrides,
  );
  if (_nameInUse(files.values, target, trimmed)) {
    throw const SymbolRenameException('Nama baru sudah dipakai simbol lain.');
  }
  final references = _collectReferences(
    files,
    target,
    kMaxReferenceResults,
  );
  if (references.isEmpty) {
    throw const SymbolRenameException('Tidak ada simbol di posisi kursor.');
  }

  final byPath = <String, List<SymbolReference>>{};
  for (final reference in references) {
    byPath.putIfAbsent(reference.path, () => <SymbolReference>[]).add(
          reference,
        );
  }
  final updatedTexts = <String, String>{};
  for (final entry in byPath.entries) {
    final file = files[entry.key];
    if (file == null) {
      continue;
    }
    var updated = file.text;
    final ordered = List<SymbolReference>.of(entry.value)
      ..sort((a, b) => b.offset.compareTo(a.offset));
    for (final reference in ordered) {
      final start = reference.offset;
      final end = start + reference.length;
      if (start < 0 || end > updated.length) {
        continue;
      }
      if (updated.substring(start, end) != target.name) {
        continue;
      }
      updated = updated.replaceRange(start, end, trimmed);
    }
    if (updated != file.text) {
      updatedTexts[entry.key] = updated;
    }
  }
  return RenamePlan(
    target: target,
    newName: trimmed,
    references: references,
    updatedTexts: updatedTexts,
  );
}

/// Validasi nama baru sesuai jenis simbolnya.
bool isValidRenameName(ReferenceTargetKind kind, String name) {
  if (kind == ReferenceTargetKind.identifier) {
    return _jsIdentifierPattern.hasMatch(name) && !_jsKeywords.contains(name);
  }
  return _cssNamePattern.hasMatch(name);
}

const int kMaxReferenceResults = 2000;

Map<String, FileIndex> _searchFiles({
  required ProjectIndex index,
  required String languageId,
  required String text,
  required String? currentPath,
  required Map<String, String> overrides,
}) {
  final files = <String, FileIndex>{};
  for (final file in index.files) {
    final path = normalizeIndexPath(file.path);
    files[path] = file;
  }
  for (final entry in overrides.entries) {
    final path = normalizeIndexPath(entry.key);
    final existing = files[path];
    final languageId = existing?.languageId ?? semanticLanguageIdForPath(path);
    if (languageId == null) {
      continue;
    }
    files[path] = indexSourceFile(
      path: path,
      languageId: languageId,
      text: entry.value,
    );
  }
  final current = currentPath == null || currentPath.isEmpty
      ? kCurrentFileReferencePath
      : normalizeIndexPath(currentPath);
  final existing = files[current];
  files[current] = indexSourceFile(
    path: current,
    languageId: existing?.languageId ?? languageId,
    text: text,
  );
  return files;
}

List<SymbolReference> _collectReferences(
  Map<String, FileIndex> files,
  ReferenceTarget target,
  int maxResults,
) {
  final result = <SymbolReference>[];
  final sortedPaths = files.keys.toList()..sort();

  void add(FileIndex file, int offset, int length, {required bool cssDecl}) {
    if (result.length >= maxResults) {
      return;
    }
    if (offset < 0 || offset + length > file.text.length) {
      return;
    }
    final position = lineColumnAtOffset(file.text, offset);
    final declarations = _declarationOffsets(file, target);
    final isDeclaration = declarations.contains(offset) ||
        (cssDecl && declarations.contains(offset - 1));
    result.add(
      SymbolReference(
        path: file.path,
        offset: offset,
        length: length,
        line: position.line,
        column: position.column,
        preview: _previewLine(file.text, offset),
        isDeclaration: isDeclaration,
      ),
    );
  }

  for (final path in sortedPaths) {
    if (result.length >= maxResults) {
      break;
    }
    final file = files[path]!;
    if (target.kind == ReferenceTargetKind.identifier) {
      if (!isScriptLanguageId(file.languageId)) {
        continue;
      }
      for (final offset in _scriptIdentifierOffsets(
        file.text,
        target.name,
      )) {
        add(file, offset, target.name.length, cssDecl: false);
        if (result.length >= maxResults) {
          break;
        }
      }
      continue;
    }

    final isId = target.kind == ReferenceTargetKind.cssId;
    if (file.languageId == 'css' || file.languageId == 'scss') {
      for (final offset in _cssSelectorOffsets(
        file.text,
        target.name,
        isId: isId,
      )) {
        add(file, offset, target.name.length, cssDecl: true);
        if (result.length >= maxResults) {
          break;
        }
      }
      continue;
    }
    if (file.languageId == 'html') {
      for (final offset in _htmlAttributeOffsets(
        file.text,
        target.name,
        languageId: 'html',
        isId: isId,
      )) {
        add(file, offset, target.name.length, cssDecl: false);
        if (result.length >= maxResults) {
          break;
        }
      }
      if (result.length >= maxResults) {
        continue;
      }
      // Selector CSS di dalam blok <style> pada HTML ikut dihitung.
      final styleBlock = RegExp(
        r'<style\b[^>]*>([\s\S]*?)</style>',
        caseSensitive: false,
      );
      for (final match in styleBlock.allMatches(
        _maskHtmlComments(file.text),
      )) {
        final inner = match.group(1);
        if (inner == null || inner.trim().isEmpty) {
          continue;
        }
        final contentStart = match.start + match.group(0)!.indexOf('>') + 1;
        for (final offset in _cssSelectorOffsets(
          inner,
          target.name,
          isId: isId,
        )) {
          add(
            file,
            contentStart + offset,
            target.name.length,
            cssDecl: true,
          );
          if (result.length >= maxResults) {
            break;
          }
        }
        if (result.length >= maxResults) {
          break;
        }
      }
      continue;
    }
    if (isScriptLanguageId(file.languageId)) {
      for (final offset in _jsxClassAttributeOffsets(
        file.text,
        target.name,
        isId: isId,
      )) {
        add(file, offset, target.name.length, cssDecl: false);
        if (result.length >= maxResults) {
          break;
        }
      }
    }
  }

  result.sort((a, b) {
    final byPath = a.path.compareTo(b.path);
    if (byPath != 0) {
      return byPath;
    }
    return a.offset.compareTo(b.offset);
  });
  return result;
}

Set<int> _declarationOffsets(FileIndex file, ReferenceTarget target) {
  final offsets = <int>{};
  for (final symbol in file.symbols) {
    if (symbol.name != target.name) {
      continue;
    }
    final matchesKind = target.kind == ReferenceTargetKind.identifier
        ? !symbol.isCss
        : target.kind == ReferenceTargetKind.cssId
            ? symbol.kind == SymbolKind.cssId
            : symbol.kind == SymbolKind.cssClass;
    if (matchesKind) {
      offsets.add(symbol.offset);
    }
  }
  return offsets;
}

Iterable<int> _scriptIdentifierOffsets(String text, String name) sync* {
  final masked = maskJavaScriptForSearch(text);
  final pattern = RegExp(_escapeRegExp(name));
  for (final match in pattern.allMatches(masked)) {
    final start = match.start;
    final end = match.end;
    if (start > 0 && _isJsIdentChar(text.codeUnitAt(start - 1))) {
      continue;
    }
    if (end < text.length && _isJsIdentChar(text.codeUnitAt(end))) {
      continue;
    }
    if (masked.substring(start, end) != name) {
      continue;
    }
    yield start;
  }
}

String _maskCss(String text) {
  final out = StringBuffer();
  var inBlock = false;
  String? quote;
  var i = 0;
  final length = text.length;
  while (i < length) {
    final char = text[i];
    final next = i + 1 < length ? text[i + 1] : '';
    if (inBlock) {
      if (char == '*' && next == '/') {
        out.write('  ');
        i += 2;
        inBlock = false;
      } else {
        out.write(char == '\n' || char == '\r' ? char : ' ');
        i++;
      }
      continue;
    }
    if (quote != null) {
      if (char == r'\' && i + 1 < length) {
        out.write('  ');
        i += 2;
        continue;
      }
      if (char == quote) {
        out.write(' ');
        quote = null;
        i++;
        continue;
      }
      out.write(char == '\n' || char == '\r' ? char : ' ');
      i++;
      continue;
    }
    if (char == '/' && next == '*') {
      inBlock = true;
      out.write('  ');
      i += 2;
      continue;
    }
    if (char == '"' || char == "'") {
      quote = char;
      out.write(' ');
      i++;
      continue;
    }
    out.write(char);
    i++;
  }
  return out.toString();
}

String _maskHtmlComments(String text) {
  final comment = RegExp(r'<!--[\s\S]*?-->');
  return text.replaceAllMapped(comment, (match) {
    return match.group(0)!.replaceAll(RegExp(r'[^\n\r]'), ' ');
  });
}

/// Offset awal nama pada selector CSS (`.nama` / `#nama`).
Iterable<int> _cssSelectorOffsets(
  String text,
  String name, {
  required bool isId,
}) sync* {
  final masked = _maskCss(text);
  final marker = isId ? '#' : '.';
  final pattern = RegExp(
    '${_escapeRegExp(marker)}${_escapeRegExp(name)}',
  );
  for (var brace = 0; brace < masked.length; brace++) {
    if (masked.codeUnitAt(brace) != 123) {
      continue;
    }
    var segmentStart = 0;
    for (var i = brace - 1; i >= 0; i--) {
      final char = masked[i];
      if (char == '}' || char == '{' || char == ';') {
        segmentStart = i + 1;
        break;
      }
    }
    final selector = masked.substring(segmentStart, brace);
    final trimmed = selector.trim();
    if (trimmed.isEmpty || trimmed.startsWith('@')) {
      continue;
    }
    for (final match in pattern.allMatches(selector)) {
      final end = match.end;
      if (end < selector.length && _isCssNameChar(selector.codeUnitAt(end))) {
        continue;
      }
      yield segmentStart + match.start + 1;
    }
  }
}

/// Offset awal token class/id di atribut HTML atau JSX.
Iterable<int> _htmlAttributeOffsets(
  String text,
  String name, {
  required String languageId,
  required bool isId,
}) sync* {
  final commentMasked = _maskHtmlComments(text);
  final isJsx = areJsxLanguages(languageId);
  final pattern = isId
      ? RegExp(
          r'''\bid\s*=\s*(?:"([^"]*)"|'([^']*)')''',
          caseSensitive: false,
        )
      : isJsx
          ? RegExp(
              r'''\bclassName\s*=\s*(?:"([^"]*)"|'([^']*)'|\{\s*["'`]([^"'`]*)["'`]\s*\})''',
            )
          : RegExp(
              r'''\bclass\s*=\s*(?:"([^"]*)"|'([^']*)')''',
              caseSensitive: false,
            );
  for (final match in pattern.allMatches(commentMasked)) {
    final groupIndex = match.group(1) != null
        ? 1
        : match.group(2) != null
            ? 2
            : match.group(3) != null
                ? 3
                : -1;
    if (groupIndex < 0) {
      continue;
    }
    final value = match.group(groupIndex)!;
    final valueStart =
        match.start + match.group(0)!.indexOf(match.group(groupIndex)!);
    for (final token in RegExp(r'\S+').allMatches(value)) {
      final word = token.group(0)!;
      if (word != name || word.contains(r'$')) {
        continue;
      }
      yield valueStart + token.start;
    }
  }
}

/// Offset kelas/id di atribut `className`/`id` JSX/TSX.
Iterable<int> _jsxClassAttributeOffsets(
  String text,
  String name, {
  required bool isId,
}) sync* {
  final commentMasked = _maskHtmlComments(text);
  final pattern = isId
      ? RegExp(
          r'''\bid\s*=\s*(?:"([^"]*)"|'([^']*)'|\{\s*["'`]([^"'`]*)["'`]\s*\})''',
        )
      : RegExp(
          r'''\bclassName\s*=\s*(?:"([^"]*)"|'([^']*)'|\{\s*["'`]([^"'`]*)["'`]\s*\})''',
        );
  for (final match in pattern.allMatches(commentMasked)) {
    final groupIndex = match.group(1) != null
        ? 1
        : match.group(2) != null
            ? 2
            : match.group(3) != null
                ? 3
                : -1;
    if (groupIndex < 0) {
      continue;
    }
    final value = match.group(groupIndex)!;
    final valueStart =
        match.start + match.group(0)!.indexOf(match.group(groupIndex)!);
    for (final token in RegExp(r'\S+').allMatches(value)) {
      final word = token.group(0)!;
      if (word != name || word.contains(r'$')) {
        continue;
      }
      yield valueStart + token.start;
    }
  }
}

/// Bahasa JSX/TSX yang memakai atribut `className`.
bool areJsxLanguages(String languageId) =>
    languageId == 'jsx' || languageId == 'tsx';

String _escapeRegExp(String value) =>
    value.replaceAllMapped(RegExp(r'[.*+?^${}()|[\]\\]'), (m) => '\\${m[0]}');

String _previewLine(String text, int offset) {
  final safe = offset.clamp(0, text.length).toInt();
  var start = safe;
  while (start > 0 && text.codeUnitAt(start - 1) != 10) {
    start--;
  }
  var end = safe;
  while (end < text.length && text.codeUnitAt(end) != 10) {
    end++;
  }
  var line = text.substring(start, end).replaceAll('\r', '').trim();
  if (line.length > 120) {
    line = '${line.substring(0, 117)}...';
  }
  return line;
}

bool _nameInUse(
  Iterable<FileIndex> files,
  ReferenceTarget target,
  String name,
) {
  for (final file in files) {
    for (final symbol in file.symbols) {
      if (symbol.name != name) {
        continue;
      }
      if (target.kind == ReferenceTargetKind.identifier && !symbol.isCss) {
        return true;
      }
      if (target.kind == ReferenceTargetKind.cssClass &&
          symbol.kind == SymbolKind.cssClass) {
        return true;
      }
      if (target.kind == ReferenceTargetKind.cssId &&
          symbol.kind == SymbolKind.cssId) {
        return true;
      }
    }
    if (target.kind == ReferenceTargetKind.cssClass &&
        file.usedClasses.contains(name)) {
      return true;
    }
    if (target.kind == ReferenceTargetKind.cssId &&
        file.usedIds.contains(name)) {
      return true;
    }
  }
  return false;
}
