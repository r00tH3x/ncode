/// Indeks semantik offline untuk proyek Ncode.
///
/// Modul ini murni Dart (tanpa Flutter/IO) supaya bisa diuji cepat dan
/// dipakai baik oleh [ProjectIndexService] maupun mesin autocomplete.
/// Yang diindeks adalah bahasa web yang paling sering dipakai di HP:
/// JavaScript/TypeScript (termasuk JSX/TSX), HTML, dan CSS/SCSS.
///
/// Sifatnya heuristik dan toleran: bukan parser/compiler penuh, tetapi cukup
/// untuk saran lintas file, member setelah titik, path import, serta
/// go-to-definition.
library;

import 'dart:math' as math;

/// Jenis simbol yang disimpan di indeks.
enum SymbolKind {
  function,
  classType,
  variable,
  method,
  property,
  cssClass,
  cssId,
}

/// Bahasa yang punya ekstraksi semantik.
const Set<String> kSemanticLanguageIds = <String>{
  'js',
  'jsx',
  'ts',
  'tsx',
  'css',
  'scss',
  'html',
};

/// Bahasa script (JS/TS/JSX/TSX) yang mendukung import & member.
bool isScriptLanguageId(String languageId) =>
    languageId == 'js' ||
    languageId == 'jsx' ||
    languageId == 'ts' ||
    languageId == 'tsx';

/// Satu simbol hasil indeks.
class IndexedSymbol {
  const IndexedSymbol({
    required this.name,
    required this.kind,
    required this.path,
    required this.offset,
    required this.line,
    required this.column,
    this.container,
    this.exported = false,
  });

  final String name;
  final SymbolKind kind;

  /// Path relatif proyek dengan pemisah `/`.
  final String path;

  /// Offset karakter di dalam file.
  final int offset;

  /// Baris 1-based.
  final int line;

  /// Kolom 1-based.
  final int column;

  /// Nama class/object pemilik untuk member (method/property).
  final String? container;

  final bool exported;

  bool get isMember => container != null;

  bool get isCss => kind == SymbolKind.cssClass || kind == SymbolKind.cssId;
}

/// Binding import lokal di sebuah file script.
class ImportBinding {
  const ImportBinding({
    required this.localName,
    required this.specifier,
    required this.offset,
    required this.line,
    required this.column,
    this.importedName,
    this.isNamespace = false,
    this.isDefault = false,
  });

  /// Nama lokal yang tersedia di file pengimpor.
  final String localName;

  /// Nama yang diimpor dari file tujuan. `null` untuk namespace.
  final String? importedName;

  /// Specifier apa adanya, mis. `./utils` atau `../components/Card`.
  final String specifier;

  final bool isNamespace;
  final bool isDefault;
  final int offset;
  final int line;
  final int column;
}

/// Rentang body class di sebuah file script (untuk mendeteksi `this.`).
class ClassRange {
  const ClassRange({
    required this.name,
    required this.bodyStart,
    required this.bodyEnd,
  });

  final String name;

  /// Offset `{` pembuka body class.
  final int bodyStart;

  /// Offset `}` penutup body class.
  final int bodyEnd;

  bool contains(int offset) => offset > bodyStart && offset < bodyEnd;
}

/// Hasil indeks satu file.
class FileIndex {
  FileIndex({
    required this.path,
    required this.languageId,
    required this.text,
    required this.symbols,
    required this.imports,
    required this.classes,
    required this.typedVariables,
    required this.usedClasses,
    required this.usedIds,
    this.defaultExportName,
  });

  final String path;
  final String languageId;
  final String text;
  final List<IndexedSymbol> symbols;
  final List<ImportBinding> imports;
  final List<ClassRange> classes;

  /// Perkiraan tipe variabel/parameter: nama → nama class/tipe.
  final Map<String, String> typedVariables;

  /// Class yang dipakai di HTML (`class="..."`) atau JSX (`className="..."`).
  final Set<String> usedClasses;

  /// Id yang dipakai di HTML/JSX.
  final Set<String> usedIds;

  /// Nama export default kalau berupa identifier.
  final String? defaultExportName;

  Iterable<IndexedSymbol> get topLevelSymbols =>
      symbols.where((symbol) => symbol.container == null);

  List<IndexedSymbol> membersOf(String owner) => symbols
      .where((symbol) => symbol.container == owner)
      .toList(growable: false);

  IndexedSymbol? topLevelNamed(String name) {
    for (final symbol in symbols) {
      if (symbol.container == null && symbol.name == name) {
        return symbol;
      }
    }
    return null;
  }

  IndexedSymbol? memberNamed(String owner, String name) {
    for (final symbol in symbols) {
      if (symbol.container == owner && symbol.name == name) {
        return symbol;
      }
    }
    return null;
  }

  ImportBinding? importNamed(String localName) {
    for (final binding in imports) {
      if (binding.localName == localName) {
        return binding;
      }
    }
    return null;
  }

  ClassRange? classRangeAt(int offset) {
    ClassRange? found;
    for (final range in classes) {
      if (range.contains(offset)) {
        if (found == null ||
            range.bodyEnd - range.bodyStart < found.bodyEnd - found.bodyStart) {
          found = range;
        }
      }
    }
    return found;
  }

  /// IndexedSymbol top-level default export (fallback kalau bukan identifier).
  IndexedSymbol? defaultExportSymbol() {
    final named = defaultExportName;
    if (named != null) {
      final direct = topLevelNamed(named);
      if (direct != null) {
        return direct;
      }
    }
    for (final symbol in symbols) {
      if (symbol.container == null && symbol.exported) {
        return symbol;
      }
    }
    for (final symbol in symbols) {
      if (symbol.container == null && !symbol.isCss) {
        return symbol;
      }
    }
    return null;
  }

  IndexedSymbol? firstTopLevelNonCss() {
    for (final symbol in symbols) {
      if (symbol.container == null && !symbol.isCss) {
        return symbol;
      }
    }
    return null;
  }
}

/// Nama yang disarankan beserta file sumbernya.
class NamedSource {
  const NamedSource({
    required this.name,
    required this.path,
    required this.isDefinition,
  });

  final String name;
  final String path;
  final bool isDefinition;
}

/// Indeks gabungan seluruh file proyek.
class ProjectIndex {
  ProjectIndex._();

  factory ProjectIndex.empty() => ProjectIndex._();

  factory ProjectIndex.fromFiles(
    Iterable<FileIndex> files, {
    Iterable<String> paths = const <String>[],
  }) {
    final index = ProjectIndex._();
    for (final file in files) {
      final path = normalizeIndexPath(file.path);
      index._files[path] = file;
    }
    final allPaths = <String>{};
    for (final path in paths) {
      final normalized = normalizeIndexPath(path);
      if (normalized.isNotEmpty) {
        allPaths.add(normalized);
      }
    }
    if (allPaths.isEmpty) {
      allPaths.addAll(index._files.keys);
    }
    index._paths = allPaths.toList()..sort();
    return index;
  }

  final Map<String, FileIndex> _files = <String, FileIndex>{};
  List<String> _paths = <String>[];

  bool _built = false;
  Map<String, List<IndexedSymbol>> _topLevelByName =
      <String, List<IndexedSymbol>>{};
  Map<String, List<IndexedSymbol>> _membersByOwner =
      <String, List<IndexedSymbol>>{};
  Map<String, IndexedSymbol> _cssClassDefs = <String, IndexedSymbol>{};
  Map<String, IndexedSymbol> _cssIdDefs = <String, IndexedSymbol>{};
  Map<String, String> _classUsagePaths = <String, String>{};
  Map<String, String> _idUsagePaths = <String, String>{};
  List<IndexedSymbol> _topLevelBest = <IndexedSymbol>[];
  List<NamedSource> _classSources = <NamedSource>[];
  List<NamedSource> _idSources = <NamedSource>[];

  /// Semua path file proyek (untuk pelengkapan path import).
  List<String> get paths => List<String>.unmodifiable(_paths);

  Iterable<FileIndex> get files => _files.values;

  int get fileCount => _files.length;

  FileIndex? file(String path) => _files[normalizeIndexPath(path)];

  /// Mengganti indeks satu file tanpa memindai ulang seluruh proyek.
  void replaceFile(FileIndex file) {
    final path = normalizeIndexPath(file.path);
    _files[path] = file;
    if (!_paths.contains(path)) {
      _paths = <String>[..._paths, path]..sort();
    }
    _built = false;
  }

  void removeFile(String path) {
    final normalized = normalizeIndexPath(path);
    if (_files.remove(normalized) != null || _paths.remove(normalized)) {
      _built = false;
    }
  }

  void replacePaths(Iterable<String> paths) {
    final next = <String>{};
    for (final path in paths) {
      final normalized = normalizeIndexPath(path);
      if (normalized.isNotEmpty) {
        next.add(normalized);
      }
    }
    _paths = next.toList()..sort();
  }

  void _ensureBuilt() {
    if (_built) {
      return;
    }
    _built = true;
    _topLevelByName = <String, List<IndexedSymbol>>{};
    _membersByOwner = <String, List<IndexedSymbol>>{};
    _cssClassDefs = <String, IndexedSymbol>{};
    _cssIdDefs = <String, IndexedSymbol>{};
    _classUsagePaths = <String, String>{};
    _idUsagePaths = <String, String>{};

    final sortedPaths = _files.keys.toList()..sort();
    for (final path in sortedPaths) {
      final file = _files[path]!;
      for (final symbol in file.symbols) {
        if (symbol.kind == SymbolKind.cssClass) {
          final existing = _cssClassDefs[symbol.name];
          if (existing == null || _preferCssDefinition(symbol, existing)) {
            _cssClassDefs[symbol.name] = symbol;
          }
          continue;
        }
        if (symbol.kind == SymbolKind.cssId) {
          final existing = _cssIdDefs[symbol.name];
          if (existing == null || _preferCssDefinition(symbol, existing)) {
            _cssIdDefs[symbol.name] = symbol;
          }
          continue;
        }
        if (symbol.container == null) {
          _topLevelByName
              .putIfAbsent(symbol.name, () => <IndexedSymbol>[])
              .add(symbol);
        } else {
          _membersByOwner
              .putIfAbsent(symbol.container!, () => <IndexedSymbol>[])
              .add(symbol);
        }
      }
      for (final name in file.usedClasses) {
        _classUsagePaths.putIfAbsent(name, () => path);
      }
      for (final name in file.usedIds) {
        _idUsagePaths.putIfAbsent(name, () => path);
      }
    }

    _topLevelBest = _topLevelByName.entries.map((entry) {
      final candidates = List<IndexedSymbol>.of(entry.value)
        ..sort((a, b) {
          final rank = _symbolRank(b).compareTo(_symbolRank(a));
          if (rank != 0) {
            return rank;
          }
          final pathCompare = a.path.compareTo(b.path);
          if (pathCompare != 0) {
            return pathCompare;
          }
          return a.offset.compareTo(b.offset);
        });
      return candidates.first;
    }).toList()
      ..sort((a, b) => a.name.compareTo(b.name));

    _classSources = _buildNamedSources(_cssClassDefs, _classUsagePaths);
    _idSources = _buildNamedSources(_cssIdDefs, _idUsagePaths);
  }

  List<NamedSource> _buildNamedSources(
    Map<String, IndexedSymbol> defs,
    Map<String, String> usages,
  ) {
    final names = <String>{...defs.keys, ...usages.keys}.toList()..sort();
    return names.map((name) {
      final definition = defs[name];
      if (definition != null) {
        return NamedSource(
          name: name,
          path: definition.path,
          isDefinition: true,
        );
      }
      return NamedSource(
        name: name,
        path: usages[name] ?? '',
        isDefinition: false,
      );
    }).toList(growable: false);
  }

  bool _preferCssDefinition(IndexedSymbol next, IndexedSymbol current) {
    final nextIsCss = next.path.toLowerCase().endsWith('.css') ||
        next.path.toLowerCase().endsWith('.scss');
    final currentIsCss = current.path.toLowerCase().endsWith('.css') ||
        current.path.toLowerCase().endsWith('.scss');
    if (nextIsCss != currentIsCss) {
      return nextIsCss;
    }
    if (next.exported != current.exported) {
      return next.exported;
    }
    final pathCompare = next.path.compareTo(current.path);
    if (pathCompare != 0) {
      return pathCompare < 0;
    }
    return next.offset < current.offset;
  }

  int _symbolRank(IndexedSymbol symbol) {
    var rank = 0;
    if (symbol.exported) {
      rank += 100;
    }
    switch (symbol.kind) {
      case SymbolKind.classType:
        rank += 40;
      case SymbolKind.function:
        rank += 30;
      case SymbolKind.variable:
        rank += 10;
      case SymbolKind.method:
      case SymbolKind.property:
      case SymbolKind.cssClass:
      case SymbolKind.cssId:
        break;
    }
    return rank;
  }

  /// Semua definisi top-level dengan nama [name] (lintas file).
  List<IndexedSymbol> topLevelDefinitionsNamed(String name) {
    _ensureBuilt();
    return List<IndexedSymbol>.unmodifiable(
      _topLevelByName[name] ?? const <IndexedSymbol>[],
    );
  }

  /// Definisi member untuk pemilik [owner] (class/object).
  List<IndexedSymbol> membersOf(String owner) {
    _ensureBuilt();
    return List<IndexedSymbol>.unmodifiable(
      _membersByOwner[owner] ?? const <IndexedSymbol>[],
    );
  }

  /// Satu simbol top-level terbaik per nama, untuk saran lintas file.
  List<IndexedSymbol> get topLevelSymbols {
    _ensureBuilt();
    return List<IndexedSymbol>.unmodifiable(_topLevelBest);
  }

  /// Class CSS (definisi CSS + pemakaian di HTML/JSX), urut nama.
  List<NamedSource> get classSources {
    _ensureBuilt();
    return List<NamedSource>.unmodifiable(_classSources);
  }

  /// Id CSS (definisi CSS + pemakaian di HTML/JSX), urut nama.
  List<NamedSource> get idSources {
    _ensureBuilt();
    return List<NamedSource>.unmodifiable(_idSources);
  }

  /// Definisi CSS class (bukan sekadar pemakaian di HTML).
  IndexedSymbol? cssClassDefinition(String name) {
    _ensureBuilt();
    return _cssClassDefs[name];
  }

  IndexedSymbol? cssIdDefinition(String name) {
    _ensureBuilt();
    return _cssIdDefs[name];
  }
}

/// Normalisasi path relatif proyek: `/`, tanpa `./`, tanpa segmen kosong.
String normalizeIndexPath(String path) {
  final parts = <String>[];
  for (final segment in path.replaceAll('\\', '/').split('/')) {
    if (segment.isEmpty || segment == '.') {
      continue;
    }
    if (segment == '..') {
      if (parts.isNotEmpty) {
        parts.removeLast();
      }
      continue;
    }
    parts.add(segment);
  }
  return parts.join('/');
}

/// Folder induk dari path relatif proyek (string kosong untuk root).
String indexDirectoryOf(String path) {
  final normalized = normalizeIndexPath(path);
  final slash = normalized.lastIndexOf('/');
  return slash < 0 ? '' : normalized.substring(0, slash);
}

/// Menggabungkan path relatif terhadap file [fromPath].
///
/// Mengembalikan `null` kalau relative naik keluar dari akar proyek.
String? joinIndexPath(String fromPath, String relative) {
  final parts = <String>[];
  final fromDir = indexDirectoryOf(fromPath);
  if (fromDir.isNotEmpty) {
    parts.addAll(fromDir.split('/'));
  }
  for (final segment in relative.replaceAll('\\', '/').split('/')) {
    if (segment.isEmpty || segment == '.') {
      continue;
    }
    if (segment == '..') {
      if (parts.isEmpty) {
        return null;
      }
      parts.removeLast();
      continue;
    }
    parts.add(segment);
  }
  return parts.join('/');
}

/// Path relatif [absolutePath] terhadap [rootPath], atau `null` kalau di luar.
String? projectRelativePath(String rootPath, String absolutePath) {
  var root = rootPath.replaceAll('\\', '/');
  while (root.length > 1 && root.endsWith('/')) {
    root = root.substring(0, root.length - 1);
  }
  final path = absolutePath.replaceAll('\\', '/');
  if (root.isEmpty || path == root || !path.startsWith('$root/')) {
    return null;
  }
  return normalizeIndexPath(path.substring(root.length + 1));
}

/// Baris/kolom (1-based) untuk [offset] di dalam [text].
LineColumn lineColumnAtOffset(String text, int offset) =>
    _LineMap(text).lineColumn(offset);

/// Bahasa semantik berdasarkan ekstensi file.
String? semanticLanguageIdForPath(String path) {
  final name = path.replaceAll('\\', '/').split('/').last;
  final dot = name.lastIndexOf('.');
  if (dot < 0 || dot == name.length - 1) {
    return null;
  }
  switch (name.substring(dot + 1).toLowerCase()) {
    case 'html':
    case 'htm':
    case 'xhtml':
      return 'html';
    case 'vue':
      return 'html';
    case 'css':
      return 'css';
    case 'scss':
    case 'sass':
      return 'scss';
    case 'js':
    case 'mjs':
    case 'cjs':
      return 'js';
    case 'jsx':
      return 'jsx';
    case 'ts':
      return 'ts';
    case 'tsx':
      return 'tsx';
  }
  return null;
}

/// Specifier import relatif dari [fromPath] menuju [targetPath].
///
/// Untuk proyek TypeScript, ekstensi `.ts`/`.tsx` dilepas karena TypeScript
/// menolak import berekstensi itu kecuali opsi khusus aktif.
String relativeImportSpecifier({
  required String fromPath,
  required String targetPath,
  required String languageId,
}) {
  final fromDir = indexDirectoryOf(fromPath);
  final fromParts =
      fromDir.isEmpty ? const <String>[] : fromDir.split('/').toList();
  final targetParts = normalizeIndexPath(targetPath).split('/');
  var common = 0;
  while (common < fromParts.length &&
      common < targetParts.length &&
      fromParts[common] == targetParts[common]) {
    common++;
  }
  final relativeParts = <String>[
    ...List<String>.filled(fromParts.length - common, '..'),
    ...targetParts.sublist(common),
  ];
  var specifier = relativeParts.join('/');
  if (specifier.isEmpty) {
    return './';
  }
  if (!specifier.startsWith('.')) {
    specifier = './$specifier';
  }
  if (languageId == 'ts' || languageId == 'tsx') {
    final lower = specifier.toLowerCase();
    if (!lower.endsWith('.d.ts')) {
      if (lower.endsWith('.tsx')) {
        specifier = specifier.substring(0, specifier.length - 4);
      } else if (lower.endsWith('.ts')) {
        specifier = specifier.substring(0, specifier.length - 3);
      }
    }
  }
  return specifier;
}

const List<String> _importExtensions = <String>[
  'ts',
  'tsx',
  'js',
  'jsx',
  'mjs',
  'cjs',
  'json',
  'css',
  'scss',
  'sass',
  'vue',
  'mts',
  'cts',
];

const Map<String, List<String>> _scriptExtensionSwaps = <String, List<String>>{
  '.js': <String>['.ts', '.tsx', '.jsx', '.mjs', '.cjs'],
  '.jsx': <String>['.tsx', '.ts', '.js'],
  '.ts': <String>['.tsx', '.js', '.jsx'],
  '.tsx': <String>['.ts', '.jsx', '.js'],
  '.mjs': <String>['.mts', '.ts', '.js'],
  '.cjs': <String>['.cts', '.ts', '.js'],
};

/// Menyelesaikan specifier import relatif ke path proyek yang tersedia.
///
/// Mengembalikan `null` untuk import paket (mis. `react`) atau kalau file
/// tujuan tidak ada di proyek.
String? resolveImportSpecifier({
  required String fromPath,
  required String specifier,
  required Iterable<String> availablePaths,
}) {
  var raw = specifier.trim();
  final query = raw.indexOf('?');
  if (query >= 0) {
    raw = raw.substring(0, query);
  }
  final hash = raw.indexOf('#');
  if (hash >= 0) {
    raw = raw.substring(0, hash);
  }
  if (raw.isEmpty) {
    return null;
  }

  String? base;
  if (raw.startsWith('/')) {
    final joined = joinIndexPath('', raw.substring(1));
    base = joined;
  } else if (raw.startsWith('.')) {
    base = joinIndexPath(fromPath, raw);
  } else {
    return null;
  }
  if (base == null || base.isEmpty) {
    return null;
  }

  final available = availablePaths.map(normalizeIndexPath).toSet();
  if (available.contains(base)) {
    return base;
  }

  final lower = base.toLowerCase();
  for (final entry in _scriptExtensionSwaps.entries) {
    if (lower.endsWith(entry.key)) {
      final stem = base.substring(0, base.length - entry.key.length);
      for (final replacement in entry.value) {
        final candidate = '$stem$replacement';
        if (available.contains(candidate)) {
          return candidate;
        }
      }
    }
  }

  for (final extension in _importExtensions) {
    final candidate = '$base.$extension';
    if (available.contains(candidate)) {
      return candidate;
    }
  }
  for (final extension in _importExtensions) {
    final candidate = '$base/index.$extension';
    if (available.contains(candidate)) {
      return candidate;
    }
  }
  return null;
}

/// Indeks satu file berdasarkan bahasa & isinya.
FileIndex indexSourceFile({
  required String path,
  required String languageId,
  required String text,
}) {
  final normalized = normalizeIndexPath(path);
  final lineMap = _LineMap(text);
  final builder = _FileIndexBuilder(
    path: normalized,
    languageId: languageId,
    text: text,
    lineMap: lineMap,
  );
  if (isScriptLanguageId(languageId)) {
    builder.extractScript();
  } else if (languageId == 'css' || languageId == 'scss') {
    _collectCssSymbols(
      source: text,
      path: normalized,
      lineMap: lineMap,
      baseOffset: 0,
      out: builder.symbols,
    );
  } else if (languageId == 'html') {
    builder.extractHtml();
  }
  return builder.build();
}

// ---------------------------------------------------------------------------
// Ekstraksi file
// ---------------------------------------------------------------------------

class _FileIndexBuilder {
  _FileIndexBuilder({
    required this.path,
    required this.languageId,
    required this.text,
    required this.lineMap,
  });

  final String path;
  final String languageId;
  final String text;
  final _LineMap lineMap;

  final List<IndexedSymbol> symbols = <IndexedSymbol>[];
  final List<ImportBinding> imports = <ImportBinding>[];
  final List<ClassRange> classes = <ClassRange>[];
  final Map<String, String> typedVariables = <String, String>{};
  final Set<String> usedClasses = <String>{};
  final Set<String> usedIds = <String>{};
  String? defaultExportName;
  final Set<String> _symbolKeys = <String>{};

  FileIndex build() => FileIndex(
        path: path,
        languageId: languageId,
        text: text,
        symbols: symbols,
        imports: imports,
        classes: classes,
        typedVariables: typedVariables,
        usedClasses: usedClasses,
        usedIds: usedIds,
        defaultExportName: defaultExportName,
      );

  void _addSymbol({
    required String name,
    required SymbolKind kind,
    required int offset,
    String? container,
    bool exported = false,
  }) {
    if (name.isEmpty) {
      return;
    }
    final safeOffset = offset.clamp(0, text.length).toInt();
    final key = '$name|$kind|$container|$safeOffset';
    if (!_symbolKeys.add(key)) {
      return;
    }
    final position = lineMap.lineColumn(safeOffset);
    symbols.add(
      IndexedSymbol(
        name: name,
        kind: kind,
        path: path,
        offset: safeOffset,
        line: position.line,
        column: position.column,
        container: container,
        exported: exported,
      ),
    );
  }

  void _addImport({
    required String localName,
    required String specifier,
    required int offset,
    String? importedName,
    bool isNamespace = false,
    bool isDefault = false,
  }) {
    if (localName.isEmpty || specifier.isEmpty) {
      return;
    }
    final safeOffset = offset.clamp(0, text.length).toInt();
    final position = lineMap.lineColumn(safeOffset);
    imports.add(
      ImportBinding(
        localName: localName,
        importedName: importedName,
        specifier: specifier,
        isNamespace: isNamespace,
        isDefault: isDefault,
        offset: safeOffset,
        line: position.line,
        column: position.column,
      ),
    );
  }

  void extractScript() {
    final masked = _maskJs(text, maskStrings: true);
    final commentMasked = _maskJs(text, maskStrings: false);

    final namedExports = <String>{};
    final depthCursor = _DepthCursor(masked);

    // export default Identifier;
    for (final match in RegExp(
      r'''(?:^|[;}\n])[ \t]*export\s+default\s+([A-Za-z_$][\w$]*)\s*(?:;|$)''',
      multiLine: true,
    ).allMatches(masked)) {
      if (depthCursor.depthAt(match.start) != 0) {
        continue;
      }
      final name = match.group(1)!;
      defaultExportName ??= name;
      namedExports.add(name);
    }

    // export { a, b as c } (tanpa from; re-export tidak dipakai lokal).
    for (final match in RegExp(
      r'''(?:^|[;}\n])[ \t]*export\s*\{([^}]*)\}(?!\s*from\b)''',
      multiLine: true,
    ).allMatches(masked)) {
      if (depthCursor.depthAt(match.start) != 0) {
        continue;
      }
      for (final item in (match.group(1) ?? '').split(',')) {
        final cleaned = item.trim();
        if (cleaned.isEmpty) {
          continue;
        }
        final local = cleaned.split(RegExp(r'\s+as\s+')).first.trim();
        if (RegExp(r'^[A-Za-z_$][\w$]*$').hasMatch(local)) {
          namedExports.add(local);
        }
      }
    }

    _extractScriptImports(commentMasked, masked);

    final classPattern = RegExp(
      r'''(?:^|[;}\n])[ \t]*(?:export\s+(?:default\s+)?)?(?:declare\s+)?(?:abstract\s+)?(class|interface|enum)\s+([A-Za-z_$][\w$]*)''',
      multiLine: true,
    );
    final typePattern = RegExp(
      r'''(?:^|[;}\n])[ \t]*(?:export\s+)?(?:declare\s+)?type\s+([A-Za-z_$][\w$]*)\b''',
      multiLine: true,
    );
    final functionPattern = RegExp(
      r'''(?:^|[;}\n])[ \t]*(?:export\s+(?:default\s+)?)?(?:declare\s+)?(?:async\s+)?function\s*\*?\s*([A-Za-z_$][\w$]*)\s*\(''',
      multiLine: true,
    );
    final variablePattern = RegExp(
      r'''(?:^|[;}\n])[ \t]*(?:export\s+)?(?:declare\s+)?(?:const|let|var)\s+([A-Za-z_$][\w$]*)\s*(?::\s*([^=;\n]+))?\s*=''',
      multiLine: true,
    );

    // Class / interface / enum.
    final typeDepth = _DepthCursor(masked);
    for (final match in classPattern.allMatches(masked)) {
      if (typeDepth.depthAt(match.start) != 0) {
        continue;
      }
      final matched = match.group(0)!;
      final keyword = match.group(1)!;
      final name = match.group(2)!;
      final nameStart = match.end - name.length;
      final exported =
          matched.contains('export') || namedExports.contains(name);
      _addSymbol(
        name: name,
        kind: SymbolKind.classType,
        offset: nameStart,
        exported: exported,
      );
      defaultExportName ??=
          matched.contains('export default') ? name : defaultExportName;
      final bodyOpen = _firstNonSpace(masked, match.end);
      if (bodyOpen < 0 || masked[bodyOpen] != '{') {
        continue;
      }
      final bodyClose = _matchingBrace(masked, bodyOpen);
      if (bodyClose < 0) {
        continue;
      }
      if (keyword == 'class') {
        classes.add(
          ClassRange(name: name, bodyStart: bodyOpen, bodyEnd: bodyClose),
        );
        _parseTypeMembers(
          masked,
          bodyOpen,
          bodyClose,
          name,
          isClass: true,
        );
      } else if (keyword == 'interface') {
        _parseTypeMembers(
          masked,
          bodyOpen,
          bodyClose,
          name,
          isClass: false,
        );
      } else {
        _parseEnumMembers(masked, bodyOpen, bodyClose, name);
      }
    }

    // Type alias (termasuk object type literal).
    final aliasDepth = _DepthCursor(masked);
    for (final match in typePattern.allMatches(masked)) {
      if (aliasDepth.depthAt(match.start) != 0) {
        continue;
      }
      final matched = match.group(0)!;
      final name = match.group(1)!;
      final nameStart = match.end - name.length;
      final exported =
          matched.contains('export') || namedExports.contains(name);
      _addSymbol(
        name: name,
        kind: SymbolKind.classType,
        offset: nameStart,
        exported: exported,
      );
      var cursor = _firstNonSpace(masked, match.end);
      if (cursor < 0) {
        continue;
      }
      if (masked[cursor] == '<') {
        final genericEnd = masked.indexOf('>', cursor);
        if (genericEnd < 0) {
          continue;
        }
        cursor = _firstNonSpace(masked, genericEnd + 1);
        if (cursor < 0) {
          continue;
        }
      }
      if (masked[cursor] == '=') {
        cursor = _firstNonSpace(masked, cursor + 1);
        if (cursor >= 0 && masked[cursor] == '{') {
          final bodyClose = _matchingBrace(masked, cursor);
          if (bodyClose >= 0) {
            _parseTypeMembers(
              masked,
              cursor,
              bodyClose,
              name,
              isClass: false,
            );
          }
        }
      }
    }

    // Function declarations.
    final functionDepth = _DepthCursor(masked);
    for (final match in functionPattern.allMatches(masked)) {
      if (functionDepth.depthAt(match.start) != 0) {
        continue;
      }
      final matched = match.group(0)!;
      final name = match.group(1)!;
      final nameStart = match.end - name.length - 1;
      final exported =
          matched.contains('export') || namedExports.contains(name);
      _addSymbol(
        name: name,
        kind: SymbolKind.function,
        offset: nameStart,
        exported: exported,
      );
      if (matched.contains('export default')) {
        defaultExportName ??= name;
      }
    }

    // Arrow functions, variable declarations, object literal members.
    final variableDepth = _DepthCursor(masked);
    for (final match in variablePattern.allMatches(masked)) {
      if (variableDepth.depthAt(match.start) != 0) {
        continue;
      }
      final matched = match.group(0)!;
      final name = match.group(1)!;
      final nameStart = match.start + matched.indexOf(name);
      final exported =
          matched.contains('export') || namedExports.contains(name);
      final annotation = match.group(2)?.trim() ?? '';
      final rhsStart = _firstNonSpace(masked, match.end);
      if (rhsStart < 0) {
        _addSymbol(
          name: name,
          kind: SymbolKind.variable,
          offset: nameStart,
          exported: exported,
        );
        continue;
      }

      final rhs = masked.substring(rhsStart);
      final arrow = RegExp(
        r'^(?:async\s+)?(?:<[^>\n]*>\s*)?(?:\([^)]*\)|[A-Za-z_$][\w$]*)\s*(?::[^=\n]+)?=>',
      ).hasMatch(rhs);
      final fnExpression = RegExp(r'^(?:async\s+)?function\b').hasMatch(rhs);
      final classExpression = RegExp(r'^class\b').hasMatch(rhs);
      final newMatch = RegExp(r'^new\s+([A-Za-z_$][\w$]*)').firstMatch(rhs);
      final objectLiteral = rhs.startsWith('{');

      final SymbolKind kind;
      if (arrow || fnExpression) {
        kind = SymbolKind.function;
      } else if (classExpression) {
        kind = SymbolKind.classType;
      } else {
        kind = SymbolKind.variable;
      }
      _addSymbol(
        name: name,
        kind: kind,
        offset: nameStart,
        exported: exported,
      );

      if (annotation.isNotEmpty) {
        final typed = RegExp(r'^([A-Z][A-Za-z0-9_$]*)(?:\s*<.*>)?$').firstMatch(
          annotation,
        );
        if (typed != null) {
          typedVariables.putIfAbsent(name, () => typed.group(1)!);
        }
      }
      if (newMatch != null) {
        typedVariables.putIfAbsent(name, () => newMatch.group(1)!);
      }
      if (objectLiteral) {
        final close = _matchingBrace(masked, rhsStart);
        if (close >= 0) {
          _parseObjectMembers(masked, rhsStart, close, name);
        }
      }
      if (classExpression) {
        final open = _firstNonSpace(masked, rhsStart + 5);
        if (open >= 0 && masked[open] == '{') {
          final close = _matchingBrace(masked, open);
          if (close >= 0) {
            classes.add(
              ClassRange(name: name, bodyStart: open, bodyEnd: close),
            );
            _parseTypeMembers(masked, open, close, name, isClass: true);
          }
        }
      }
    }

    // Parameter beranotasi tipe: `(user: User) =>` / `function f(x: Foo) {`.
    final paramListPattern =
        RegExp(r'\(([^()]*)\)\s*(?::[^={;]+)?\s*(?:=>|\{)');
    for (final match in paramListPattern.allMatches(masked)) {
      final params = match.group(1) ?? '';
      for (final param in RegExp(
        r'([A-Za-z_$][\w$]*)\s*\??:\s*([A-Z][A-Za-z0-9_$]*)',
      ).allMatches(params)) {
        final paramName = param.group(1)!;
        final typeName = param.group(2)!;
        typedVariables.putIfAbsent(paramName, () => typeName);
      }
    }

    // Pemakaian className/id di JSX/TSX.
    _collectScriptClassUsage(commentMasked);
  }

  void _extractScriptImports(String commentMasked, String masked) {
    // import ... from '...'
    final importDepth = _DepthCursor(masked);
    final importFrom = RegExp(
      r'''(?<![\w$.])import\s+(?:type\s+)?([^;'"`]*?)\s+from\s*['"]([^'"]+)['"]''',
    );
    for (final match in importFrom.allMatches(commentMasked)) {
      if (importDepth.depthAt(match.start) != 0) {
        continue;
      }
      final clause = match.group(1) ?? '';
      final specifier = match.group(2) ?? '';
      final clauseStart =
          commentMasked.indexOf(clause, match.start + 'import'.length);
      _parseImportClause(
        clause: clause,
        specifier: specifier,
        baseOffset: clauseStart < 0 ? match.start : clauseStart,
      );
    }

    // require('...')
    final requireDepth = _DepthCursor(masked);
    final requirePlain = RegExp(
      r'''(?:const|let|var)\s+([A-Za-z_$][\w$]*)\s*=\s*require\s*\(\s*['"]([^'"]+)['"]\s*\)''',
    );
    for (final match in requirePlain.allMatches(commentMasked)) {
      if (requireDepth.depthAt(match.start) != 0) {
        continue;
      }
      final localName = match.group(1)!;
      final specifier = match.group(2)!;
      _addImport(
        localName: localName,
        specifier: specifier,
        offset: match.start + match.group(0)!.indexOf(localName),
        isNamespace: true,
      );
    }

    final requireDestructured = RegExp(
      r'''(?:const|let|var)\s*\{([^}]*)\}\s*=\s*require\s*\(\s*['"]([^'"]+)['"]\s*\)''',
    );
    for (final match in requireDestructured.allMatches(commentMasked)) {
      if (requireDepth.depthAt(match.start) != 0) {
        continue;
      }
      final specifier = match.group(2)!;
      final itemsStart = match.start + match.group(0)!.indexOf('{') + 1;
      final parts = (match.group(1) ?? '').split(',');
      var cursor = itemsStart;
      for (final part in parts) {
        final trimmed = part.trim();
        final partOffset = commentMasked.indexOf(part, cursor);
        if (partOffset >= 0) {
          cursor = partOffset + part.length;
        }
        if (trimmed.isEmpty) {
          continue;
        }
        final pieces = trimmed.split(':');
        final importedName = pieces.first.trim();
        final localName = pieces.length > 1 ? pieces[1].trim() : importedName;
        if (RegExp(r'^[A-Za-z_$][\w$]*$').hasMatch(importedName) &&
            RegExp(r'^[A-Za-z_$][\w$]*$').hasMatch(localName)) {
          _addImport(
            localName: localName,
            importedName: importedName,
            specifier: specifier,
            offset: partOffset < 0 ? match.start : partOffset,
          );
        }
      }
    }
  }

  void _parseImportClause({
    required String clause,
    required String specifier,
    required int baseOffset,
  }) {
    var remaining = clause.trim();
    if (remaining.isEmpty) {
      return;
    }
    if (remaining.startsWith('type ')) {
      remaining = remaining.substring(5).trim();
    }

    var searchFrom = 0;
    int findOffset(String token) {
      final index = clause.indexOf(token, searchFrom);
      if (index >= 0) {
        searchFrom = index + token.length;
        return baseOffset + index;
      }
      return baseOffset;
    }

    final braceStart = remaining.indexOf('{');
    final braceEnd = remaining.lastIndexOf('}');
    final beforeBrace =
        braceStart >= 0 ? remaining.substring(0, braceStart).trim() : remaining;
    if (beforeBrace.isNotEmpty) {
      for (final rawToken in beforeBrace.split(',')) {
        var token = rawToken.trim();
        if (token.isEmpty) {
          continue;
        }
        if (token.startsWith('type ')) {
          token = token.substring(5).trim();
        }
        final namespace = RegExp(r'^\*\s+as\s+([A-Za-z_$][\w$]*)$').firstMatch(
          token,
        );
        if (namespace != null) {
          final local = namespace.group(1)!;
          _addImport(
            localName: local,
            specifier: specifier,
            offset: findOffset(local),
            isNamespace: true,
          );
          continue;
        }
        if (RegExp(r'^[A-Za-z_$][\w$]*$').hasMatch(token)) {
          _addImport(
            localName: token,
            specifier: specifier,
            offset: findOffset(token),
            importedName: 'default',
            isDefault: true,
          );
        }
      }
    }

    if (braceStart >= 0 && braceEnd > braceStart) {
      final inner = remaining.substring(braceStart + 1, braceEnd);
      for (final rawItem in inner.split(',')) {
        var item = rawItem.trim();
        if (item.isEmpty) {
          continue;
        }
        if (item.startsWith('type ')) {
          item = item.substring(5).trim();
        }
        final alias = RegExp(
          r'^([A-Za-z_$][\w$]*)\s+as\s+([A-Za-z_$][\w$]*)$',
        ).firstMatch(item);
        final importedName = alias != null ? alias.group(1)! : item;
        final localName = alias != null ? alias.group(2)! : item;
        if (RegExp(r'^[A-Za-z_$][\w$]*$').hasMatch(importedName) &&
            RegExp(r'^[A-Za-z_$][\w$]*$').hasMatch(localName)) {
          _addImport(
            localName: localName,
            importedName: importedName,
            specifier: specifier,
            offset: findOffset(localName),
          );
        }
      }
    }
  }

  void _collectScriptClassUsage(String commentMasked) {
    final classAttr = RegExp(
      r'''\bclassName\s*=\s*(?:"([^"]*)"|'([^']*)'|\{\s*["'`]([^"'`]*)["'`]\s*\})''',
    );
    for (final match in classAttr.allMatches(commentMasked)) {
      final value = match.group(1) ?? match.group(2) ?? match.group(3) ?? '';
      for (final token in value.split(RegExp(r'\s+'))) {
        final cleaned = token.trim();
        if (cleaned.isNotEmpty && !cleaned.contains(r'$')) {
          usedClasses.add(cleaned);
        }
      }
    }
    final idAttr = RegExp(
        r'''\bid\s*=\s*(?:"([^"]*)"|'([^']*)'|\{\s*["'`]([^"'`]*)["'`]\s*\})''');
    for (final match in idAttr.allMatches(commentMasked)) {
      final value =
          (match.group(1) ?? match.group(2) ?? match.group(3) ?? '').trim();
      if (value.isNotEmpty && !value.contains(r'$')) {
        usedIds.add(value);
      }
    }
  }

  void extractHtml() {
    final commentMasked = _maskHtmlComments(text);
    _collectHtmlClassUsage(commentMasked);

    // Kelas CSS di dalam blok <style> ikut diindeks.
    final styleBlock = RegExp(
      r'<style\b[^>]*>([\s\S]*?)</style>',
      caseSensitive: false,
    );
    for (final match in styleBlock.allMatches(commentMasked)) {
      final inner = match.group(1);
      if (inner == null || inner.trim().isEmpty) {
        continue;
      }
      final contentStart = match.start + match.group(0)!.indexOf('>') + 1;
      _collectCssSymbols(
        source: inner,
        path: path,
        lineMap: lineMap,
        baseOffset: contentStart,
        out: symbols,
      );
    }
  }

  void _collectHtmlClassUsage(String commentMasked) {
    final classAttr = RegExp(
      r'''\bclass\s*=\s*(?:"([^"]*)"|'([^']*)')''',
      caseSensitive: false,
    );
    for (final match in classAttr.allMatches(commentMasked)) {
      final value = match.group(1) ?? match.group(2) ?? '';
      for (final token in value.split(RegExp(r'\s+'))) {
        final cleaned = token.trim();
        if (cleaned.isNotEmpty) {
          usedClasses.add(cleaned);
        }
      }
    }
    final idAttr = RegExp(
      r'''\bid\s*=\s*(?:"([^"]*)"|'([^']*)')''',
      caseSensitive: false,
    );
    for (final match in idAttr.allMatches(commentMasked)) {
      final value = (match.group(1) ?? match.group(2) ?? '').trim();
      if (value.isNotEmpty) {
        usedIds.add(value);
      }
    }
  }

  void _parseTypeMembers(
    String masked,
    int bodyOpen,
    int bodyClose,
    String owner, {
    required bool isClass,
  }) {
    final classMemberPattern = RegExp(
      r'^\s*(?:(?:public|private|protected|static|readonly|abstract|async|override|declare|accessor|get|set)\s+)*(?:\*\s*)?([A-Za-z_$][\w$]*)\s*(?:[?!])?\s*(?:<[^>]*>)?\s*(\()?',
    );
    final interfaceMemberPattern = RegExp(
      r'^\s*(?:readonly\s+)?([A-Za-z_$][\w$]*)\s*(?:[?!])?\s*(?:<[^>]*>)?\s*(\()?',
    );
    final pattern = isClass ? classMemberPattern : interfaceMemberPattern;
    var depth = 0;
    var lineStart = bodyOpen + 1;
    while (lineStart < bodyClose) {
      var lineEnd = masked.indexOf('\n', lineStart);
      if (lineEnd < 0 || lineEnd > bodyClose) {
        lineEnd = bodyClose;
      }
      if (depth == 0) {
        final line = masked.substring(lineStart, lineEnd);
        final trimmed = line.trimLeft();
        if (trimmed.isNotEmpty &&
            !trimmed.startsWith('@') &&
            !trimmed.startsWith('}')) {
          final match = pattern.firstMatch(line);
          if (match != null) {
            final name = match.group(1)!;
            final isMethod = match.group(2) != null;
            if (!(isClass && name == 'constructor')) {
              // Pastikan baris interface benar-benar deklarasi, bukan sampah.
              _addSymbol(
                name: name,
                kind: isMethod ? SymbolKind.method : SymbolKind.property,
                offset: lineStart + match.start + match.group(0)!.indexOf(name),
                container: owner,
              );
            }
          }
        }
      }
      for (var i = lineStart; i < lineEnd; i++) {
        final char = masked.codeUnitAt(i);
        if (char == 123) {
          depth++;
        } else if (char == 125 && depth > 0) {
          depth--;
        }
      }
      lineStart = lineEnd + 1;
    }
  }

  void _parseObjectMembers(
    String masked,
    int bodyOpen,
    int bodyClose,
    String owner,
  ) {
    final methodPattern = RegExp(
      r'^\s*(?:async\s+)?(?:(?:get|set)\s+)?\*?\s*([A-Za-z_$][\w$]*)\s*(?:<[^>]*>)?\s*\(',
    );
    final propertyPattern = RegExp(
      r'^\s*(?:(?:get|set)\s+)?([A-Za-z_$][\w$]*)\s*(?::|\s*$|\s*=)',
    );
    var segmentStart = bodyOpen + 1;
    var braceDepth = 0;
    var parenDepth = 0;
    var bracketDepth = 0;

    void handleSegment(int start, int end) {
      if (end <= start) {
        return;
      }
      final segment = masked.substring(start, end);
      final method = methodPattern.firstMatch(segment);
      if (method != null &&
          method.group(1) != 'get' &&
          method.group(1) != 'set') {
        _addSymbol(
          name: method.group(1)!,
          kind: SymbolKind.method,
          offset:
              start + method.start + method.group(0)!.indexOf(method.group(1)!),
          container: owner,
        );
        return;
      }
      final property = propertyPattern.firstMatch(segment);
      if (property != null) {
        _addSymbol(
          name: property.group(1)!,
          kind: SymbolKind.property,
          offset: start +
              property.start +
              property.group(0)!.indexOf(property.group(1)!),
          container: owner,
        );
        return;
      }
      if (method != null) {
        _addSymbol(
          name: method.group(1)!,
          kind: SymbolKind.method,
          offset:
              start + method.start + method.group(0)!.indexOf(method.group(1)!),
          container: owner,
        );
      }
    }

    for (var i = bodyOpen + 1; i < bodyClose; i++) {
      final char = masked.codeUnitAt(i);
      if (char == 123) {
        braceDepth++;
      } else if (char == 125 && braceDepth > 0) {
        braceDepth--;
      } else if (char == 40) {
        parenDepth++;
      } else if (char == 41 && parenDepth > 0) {
        parenDepth--;
      } else if (char == 91) {
        bracketDepth++;
      } else if (char == 93 && bracketDepth > 0) {
        bracketDepth--;
      } else if (char == 44 &&
          braceDepth == 0 &&
          parenDepth == 0 &&
          bracketDepth == 0) {
        handleSegment(segmentStart, i);
        segmentStart = i + 1;
      }
    }
    handleSegment(segmentStart, bodyClose);
  }

  void _parseEnumMembers(
    String masked,
    int bodyOpen,
    int bodyClose,
    String owner,
  ) {
    final body = masked.substring(bodyOpen + 1, bodyClose);
    final pattern = RegExp(
      r'''(?:^|,|\n)\s*([A-Za-z_$][\w$]*)\s*(?==|,|\n|$)''',
    );
    for (final match in pattern.allMatches(body)) {
      _addSymbol(
        name: match.group(1)!,
        kind: SymbolKind.property,
        offset: bodyOpen +
            1 +
            match.start +
            match.group(0)!.indexOf(match.group(1)!),
        container: owner,
      );
    }
  }
}

// ---------------------------------------------------------------------------
// CSS
// ---------------------------------------------------------------------------

void _collectCssSymbols({
  required String source,
  required String path,
  required _LineMap lineMap,
  required int baseOffset,
  required List<IndexedSymbol> out,
}) {
  if (source.isEmpty) {
    return;
  }
  final masked = _maskCss(source);
  final classPattern = RegExp(r'(?<![\w-])\.(-?[A-Za-z_][\w-]*)');
  final idPattern = RegExp(r'(?<![\w-])#(-?[A-Za-z_][\w-]*)');

  void add(String name, SymbolKind kind, int relativeOffset) {
    final absolute = baseOffset + relativeOffset;
    final safe = absolute.clamp(0, lineMap.length).toInt();
    final position = lineMap.lineColumn(safe);
    out.add(
      IndexedSymbol(
        name: name,
        kind: kind,
        path: path,
        offset: safe,
        line: position.line,
        column: position.column,
      ),
    );
  }

  for (final brace in _openBraceOffsets(masked)) {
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
    for (final match in classPattern.allMatches(selector)) {
      add(match.group(1)!, SymbolKind.cssClass, segmentStart + match.start);
    }
    for (final match in idPattern.allMatches(selector)) {
      add(match.group(1)!, SymbolKind.cssId, segmentStart + match.start);
    }
  }
}

Iterable<int> _openBraceOffsets(String masked) sync* {
  for (var i = 0; i < masked.length; i++) {
    if (masked.codeUnitAt(i) == 123) {
      yield i;
    }
  }
}

// ---------------------------------------------------------------------------
// Masking komentar/string
// ---------------------------------------------------------------------------

/// Versi publik masking JS (komentar & string diganti spasi, panjang sama).
///
/// Dipakai resolver definisi untuk mencari deklarasi lokal tanpa tertipu
/// teks di dalam komentar atau string.
String maskJavaScriptForSearch(String text) => _maskJs(text, maskStrings: true);

String _maskJs(String text, {required bool maskStrings}) {
  final out = StringBuffer();
  var inLine = false;
  var inBlock = false;
  String? quote;
  var i = 0;
  final length = text.length;
  while (i < length) {
    final char = text[i];
    final next = i + 1 < length ? text[i + 1] : '';
    if (inLine) {
      if (char == '\n' || char == '\r') {
        inLine = false;
        out.write(char);
      } else {
        out.write(' ');
      }
      i++;
      continue;
    }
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
        if (maskStrings) {
          out.write('  ');
        } else {
          out.write(char);
          out.write(next);
        }
        i += 2;
        continue;
      }
      if (char == quote) {
        out.write(maskStrings ? ' ' : char);
        quote = null;
        i++;
        continue;
      }
      if (maskStrings) {
        out.write(char == '\n' || char == '\r' ? char : ' ');
      } else {
        out.write(char);
      }
      i++;
      continue;
    }
    if (char == '/' && next == '/') {
      inLine = true;
      out.write('  ');
      i += 2;
      continue;
    }
    if (char == '/' && next == '*') {
      inBlock = true;
      out.write('  ');
      i += 2;
      continue;
    }
    if (char == "'" || char == '"' || char == '`') {
      quote = char;
      out.write(maskStrings ? ' ' : char);
      i++;
      continue;
    }
    out.write(char);
    i++;
  }
  return out.toString();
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
    if (char == "'" || char == '"') {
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

// ---------------------------------------------------------------------------
// Helper posisi
// ---------------------------------------------------------------------------

class LineColumn {
  const LineColumn(this.line, this.column);

  final int line;
  final int column;
}

class _LineMap {
  _LineMap(this.text) {
    starts.add(0);
    for (var i = 0; i < text.length; i++) {
      if (text.codeUnitAt(i) == 10) {
        starts.add(i + 1);
      }
    }
  }

  final String text;
  final List<int> starts = <int>[];

  int get length => text.length;

  LineColumn lineColumn(int offset) {
    final safe = offset.clamp(0, text.length).toInt();
    var low = 0;
    var high = starts.length - 1;
    while (low <= high) {
      final mid = (low + high) >> 1;
      if (starts[mid] <= safe) {
        low = mid + 1;
      } else {
        high = mid - 1;
      }
    }
    final index = math.max(0, high);
    return LineColumn(index + 1, safe - starts[index] + 1);
  }
}

class _DepthCursor {
  _DepthCursor(this.text);

  final String text;
  int _position = 0;
  int _depth = 0;

  int depthAt(int offset) {
    final target = offset.clamp(0, text.length).toInt();
    if (target < _position) {
      _position = 0;
      _depth = 0;
    }
    while (_position < target) {
      final code = text.codeUnitAt(_position++);
      if (code == 123) {
        _depth++;
      } else if (code == 125 && _depth > 0) {
        _depth--;
      }
    }
    return _depth;
  }
}

int _firstNonSpace(String text, int offset) {
  for (var i = offset; i < text.length; i++) {
    final code = text.codeUnitAt(i);
    if (code != 32 && code != 9 && code != 10 && code != 13) {
      return i;
    }
  }
  return -1;
}

int _matchingBrace(String masked, int open) {
  var depth = 0;
  for (var i = open; i < masked.length; i++) {
    final code = masked.codeUnitAt(i);
    if (code == 123) {
      depth++;
    } else if (code == 125) {
      depth--;
      if (depth == 0) {
        return i;
      }
      if (depth < 0) {
        return -1;
      }
    }
  }
  return -1;
}
