/// Logika murni untuk terminal lokal Ncode.
///
/// Terminal ini menjalankan perintah lewat shell Android di dalam folder
/// proyek. Bagian ini sengaja tidak menyentuh `dart:io` supaya path, prompt,
/// dan riwayat perintah bisa diuji tanpa perangkat Android.
library;

/// Hasil resolusi path terminal.
class TerminalPathResult {
  const TerminalPathResult._(this.path, this.error);

  const TerminalPathResult.success(String path) : this._(path, null);

  const TerminalPathResult.failure(String error) : this._(null, error);

  final String? path;
  final String? error;

  bool get ok => path != null;
}

/// Satu baris perintah yang sudah dipisah menjadi nama dan argumen.
class TerminalLine {
  const TerminalLine(this.name, this.argument);

  final String name;
  final String argument;

  bool get isEmpty => name.isEmpty;
}

/// Memisahkan nama perintah dari argumennya tanpa mengubah isi argumen.
///
/// Tanda kutip di awal/akhir argumen dibuang supaya `open "file name.txt"`
/// dan `cd 'folder baru'` bekerja. Perintah shell tetap memakai baris asli.
TerminalLine parseTerminalLine(String input) {
  final trimmed = input.trim();
  if (trimmed.isEmpty) {
    return const TerminalLine('', '');
  }
  var index = 0;
  while (index < trimmed.length && !_isWhitespace(trimmed[index])) {
    index++;
  }
  final name = trimmed.substring(0, index);
  final rest = trimmed.substring(index).trim();
  return TerminalLine(name, _stripOuterQuotes(rest));
}

/// Menyelesaikan folder tujuan `cd` di dalam [rootPath].
///
/// Path absolut di luar proyek ditolak. `..` yang keluar dari akar proyek
/// dikembalikan ke akar supaya pengguna tidak terjebak di luar proyek.
TerminalPathResult resolveTerminalDirectory({
  required String rootPath,
  required String currentPath,
  required String argument,
}) {
  return _resolvePath(
    rootPath: rootPath,
    currentPath: currentPath,
    argument: argument,
    clampRelativeEscape: true,
  );
}

/// Menyelesaikan path file untuk perintah `open`.
TerminalPathResult resolveTerminalFile({
  required String rootPath,
  required String currentPath,
  required String argument,
}) {
  return _resolvePath(
    rootPath: rootPath,
    currentPath: currentPath,
    argument: argument,
    clampRelativeEscape: false,
  );
}

TerminalPathResult _resolvePath({
  required String rootPath,
  required String currentPath,
  required String argument,
  required bool clampRelativeEscape,
}) {
  if (rootPath.trim().isEmpty) {
    return const TerminalPathResult.failure('Folder proyek tidak tersedia.');
  }

  final root = _normalizeAbsolute(rootPath);
  final current = _normalizeAbsolute(currentPath);
  var raw = argument.trim();
  if (raw.isEmpty || raw == '~') {
    return TerminalPathResult.success(root);
  }

  String candidate;
  if (raw.startsWith('~/')) {
    candidate = _normalizeAbsolute('$root/${raw.substring(2)}');
  } else if (raw.startsWith('~')) {
    return const TerminalPathResult.failure(
      'Hanya ~ dan ~/... yang didukung.',
    );
  } else if (raw.startsWith('/')) {
    candidate = _normalizeAbsolute(raw);
  } else {
    candidate = _normalizeAbsolute('$current/$raw');
  }

  if (!_isWithin(root, candidate)) {
    if (clampRelativeEscape &&
        !raw.startsWith('/') &&
        (raw == '..' || raw.startsWith('../') || raw.startsWith('..\\'))) {
      return TerminalPathResult.success(root);
    }
    return const TerminalPathResult.failure(
      'Path di luar proyek tidak diizinkan.',
    );
  }
  return TerminalPathResult.success(candidate);
}

/// Path pendek yang ditampilkan di prompt, mis. `~` atau `~/lib`.
String terminalDisplayPath(String rootPath, String currentPath) {
  if (rootPath.trim().isEmpty) {
    return currentPath;
  }
  final root = _normalizeAbsolute(rootPath);
  final current = _normalizeAbsolute(currentPath);
  if (current == root) {
    return '~';
  }
  if (root == '/') {
    return '~$current';
  }
  if (current.startsWith('$root/')) {
    return '~/${current.substring(root.length + 1)}';
  }
  return current;
}

/// Prompt yang ditulis sebelum perintah, mis. `~/lib $ `.
String terminalPrompt(String rootPath, String currentPath) {
  return '${terminalDisplayPath(rootPath, currentPath)} \$ ';
}

/// Nama perintah bawaan terminal untuk pelengkapan perintah.
const List<String> kTerminalBuiltinCommands = <String>[
  'cd',
  'pwd',
  'clear',
  'open',
  'history',
  'help',
  'exit',
];

/// Satu entri folder untuk pelengkapan path terminal.
class TerminalPathEntry {
  const TerminalPathEntry(this.name, {required this.isDirectory});

  final String name;
  final bool isDirectory;
}

/// Informasi token yang sedang dilengkapi di input terminal.
class TerminalCompletionQuery {
  const TerminalCompletionQuery({
    required this.tokenStart,
    required this.cursor,
    required this.token,
    required this.quote,
    required this.isCommand,
    required this.command,
    required this.directoriesOnly,
  });

  final int tokenStart;
  final int cursor;
  final String token;
  final String? quote;
  final bool isCommand;
  final String command;
  final bool directoriesOnly;
}

/// Saran pelengkapan untuk token terminal.
class TerminalCompletionSuggestion {
  const TerminalCompletionSuggestion({
    required this.value,
    required this.display,
    required this.isDirectory,
    required this.isCommand,
  });

  final String value;
  final String display;
  final bool isDirectory;
  final bool isCommand;
}

/// Hasil penerapan saran pelengkapan ke input terminal.
class TerminalCompletionApplyResult {
  const TerminalCompletionApplyResult(this.text, this.cursor);

  final String text;
  final int cursor;
}

/// Menganalisis token sebelum [cursor] untuk pelengkapan perintah/path.
///
/// Kutip tunggal/ganda sederhana didukung supaya nama folder berisi spasi
/// bisa dilengkapi bertahap.
TerminalCompletionQuery parseTerminalCompletion(String input, int cursor) {
  final length = input.length;
  final position = cursor.clamp(0, length).toInt();
  String? activeQuote;
  var tokenStart = 0;
  for (var i = 0; i < position; i++) {
    final char = input[i];
    if (activeQuote != null) {
      if (char == activeQuote) {
        activeQuote = null;
      }
    } else if (char == '"' || char == "'") {
      activeQuote = char;
    } else if (_isWhitespace(char)) {
      tokenStart = i + 1;
    }
  }
  var token = input.substring(tokenStart, position);
  String? tokenQuote;
  if (token.startsWith('"') || token.startsWith("'")) {
    tokenQuote = token[0];
    token = token.substring(1);
    if (token.endsWith(tokenQuote)) {
      token = token.substring(0, token.length - 1);
    }
    if (tokenQuote == '"') {
      token = _unescapeDoubleQuoted(token);
    }
  }
  final before = input.substring(0, tokenStart).trim();
  final isCommand = before.isEmpty;
  final command = isCommand ? '' : parseTerminalLine(before).name.toLowerCase();
  return TerminalCompletionQuery(
    tokenStart: tokenStart,
    cursor: position,
    token: token,
    quote: tokenQuote,
    isCommand: isCommand,
    command: command,
    directoriesOnly: !isCommand && command == 'cd',
  );
}

/// Melengkapi nama perintah bawaan terminal.
List<TerminalCompletionSuggestion> buildTerminalCommandCompletions(
  String prefix,
) {
  final lower = prefix.toLowerCase();
  final result = <TerminalCompletionSuggestion>[];
  for (final command in kTerminalBuiltinCommands) {
    if (command.startsWith(lower)) {
      result.add(
        TerminalCompletionSuggestion(
          value: command,
          display: command,
          isDirectory: false,
          isCommand: true,
        ),
      );
    }
  }
  return result;
}

/// Melengkapi token path memakai isi folder [entries].
///
/// Nama berawalan titik disembunyikan kecuali prefix juga diawali titik.
/// Folder ditampilkan lebih dulu lalu diurutkan tanpa membedakan huruf besar.
List<TerminalCompletionSuggestion> buildTerminalPathCompletions({
  required String token,
  required List<TerminalPathEntry> entries,
  required bool directoriesOnly,
}) {
  final slash = token.lastIndexOf('/');
  final dirPrefix = slash < 0 ? '' : token.substring(0, slash + 1);
  final base = slash < 0 ? token : token.substring(slash + 1);
  final showHidden = base.startsWith('.');
  final matches = <TerminalPathEntry>[];
  for (final entry in entries) {
    if (entry.name.isEmpty || entry.name == '.' || entry.name == '..') {
      continue;
    }
    if (!showHidden && entry.name.startsWith('.')) {
      continue;
    }
    if (directoriesOnly && !entry.isDirectory) {
      continue;
    }
    if (!entry.name.startsWith(base)) {
      continue;
    }
    matches.add(entry);
  }
  matches.sort((a, b) {
    if (a.isDirectory != b.isDirectory) {
      return a.isDirectory ? -1 : 1;
    }
    final lower = a.name.toLowerCase().compareTo(b.name.toLowerCase());
    if (lower != 0) {
      return lower;
    }
    return a.name.compareTo(b.name);
  });
  return <TerminalCompletionSuggestion>[
    for (final entry in matches)
      TerminalCompletionSuggestion(
        value: '$dirPrefix${entry.name}${entry.isDirectory ? '/' : ''}',
        display: '${entry.name}${entry.isDirectory ? '/' : ''}',
        isDirectory: entry.isDirectory,
        isCommand: false,
      ),
  ];
}

/// Menerapkan [suggestion] ke [input] dan mengembalikan posisi kursor baru.
///
/// Folder unik diberi `/` agar Tab berikutnya langsung melengkapi isinya;
/// file unik diberi spasi di belakang. Nama dengan spasi/karakter shell
/// dibungkus kutip (kutip ditutup juga untuk folder supaya `Enter` langsung
/// bisa dijalankan). Kutip tunggal dipakai bila aman; kutip ganda dengan
/// escape dipakai bila nama mengandung kutip tunggal atau pengguna sudah
/// mengetik kutip ganda yang aman.
TerminalCompletionApplyResult applyTerminalCompletion({
  required String input,
  required TerminalCompletionQuery query,
  required TerminalCompletionSuggestion suggestion,
}) {
  final start = query.tokenStart.clamp(0, input.length).toInt();
  final end = query.cursor.clamp(start, input.length).toInt();
  String replacement;
  if (query.isCommand) {
    replacement = '${suggestion.value} ';
  } else {
    final value = suggestion.value;
    final needsQuotes = query.quote != null || _needsTerminalQuotes(value);
    if (needsQuotes) {
      final quote = _pickTerminalQuote(value, query.quote);
      final body = quote == '"' ? _escapeInDoubleQuotes(value) : value;
      replacement = '$quote$body$quote${suggestion.isDirectory ? '' : ' '}';
    } else {
      replacement = suggestion.isDirectory ? value : '$value ';
    }
  }
  final text = input.replaceRange(start, end, replacement);
  return TerminalCompletionApplyResult(
    text,
    (start + replacement.length).clamp(0, text.length).toInt(),
  );
}

/// Riwayat perintah terminal.
///
/// Bisa diisi [initialEntries] dari penyimpanan persisten per proyek.
class TerminalHistory {
  TerminalHistory({
    this.maxEntries = 200,
    Iterable<String> initialEntries = const <String>[],
  }) {
    for (final entry in initialEntries) {
      add(entry);
    }
  }

  final int maxEntries;
  final List<String> _entries = <String>[];
  int _cursor = 0;

  List<String> get entries => List<String>.unmodifiable(_entries);

  bool get isEmpty => _entries.isEmpty;

  int get length => _entries.length;

  void add(String command) {
    final value = command.trim();
    if (value.isEmpty) {
      return;
    }
    if (_entries.isNotEmpty && _entries.last == value) {
      _cursor = _entries.length;
      return;
    }
    _entries.add(value);
    if (_entries.length > maxEntries) {
      _entries.removeAt(0);
    }
    _cursor = _entries.length;
  }

  /// Kembali ke perintah terbaru saat pengguna mulai mengetik lagi.
  void resetCursor() {
    _cursor = _entries.length;
  }

  /// Perintah sebelumnya, atau `null` kalau sudah di paling awal.
  String? previous() {
    if (_entries.isEmpty) {
      return null;
    }
    if (_cursor > 0) {
      _cursor--;
    }
    return _entries[_cursor];
  }

  /// Perintah berikutnya, atau string kosong kalau sudah di ujung terbaru.
  String? next() {
    if (_entries.isEmpty) {
      return null;
    }
    if (_cursor < _entries.length - 1) {
      _cursor++;
      return _entries[_cursor];
    }
    _cursor = _entries.length;
    return '';
  }
}

String _normalizeAbsolute(String path) {
  final replaced = path.replaceAll('\\', '/');
  final absolute = replaced.startsWith('/') ? replaced : '/$replaced';
  final parts = <String>[];
  for (final part in absolute.split('/')) {
    if (part.isEmpty || part == '.') {
      continue;
    }
    if (part == '..') {
      if (parts.isNotEmpty) {
        parts.removeLast();
      }
      continue;
    }
    parts.add(part);
  }
  return '/${parts.join('/')}';
}

bool _isWithin(String root, String path) {
  if (root == '/') {
    return path.startsWith('/');
  }
  return path == root || path.startsWith('$root/');
}

bool _isWhitespace(String char) {
  return char == ' ' || char == '\t' || char == '\n' || char == '\r';
}

bool _needsTerminalQuotes(String value) {
  for (var i = 0; i < value.length; i++) {
    final char = value[i];
    if (char == ' ' ||
        char == '\t' ||
        char == '\n' ||
        char == '\r' ||
        char == '"' ||
        char == "'" ||
        char == '\\' ||
        char == '\$' ||
        char == '`' ||
        char == '&' ||
        char == ';' ||
        char == '|' ||
        char == '<' ||
        char == '>' ||
        char == '(' ||
        char == ')' ||
        char == '*' ||
        char == '?' ||
        char == '[' ||
        char == ']' ||
        char == '{' ||
        char == '}' ||
        char == '#') {
      return true;
    }
  }
  return false;
}

String _pickTerminalQuote(String value, String? existingQuote) {
  final hasSingleQuote = value.contains("'");
  if (!hasSingleQuote) {
    if (existingQuote == '"' && !_hasDoubleQuoteHazards(value)) {
      return '"';
    }
    return "'";
  }
  return '"';
}

bool _hasDoubleQuoteHazards(String value) {
  return value.contains(r'$') ||
      value.contains('`') ||
      value.contains('\\') ||
      value.contains('"');
}

String _escapeInDoubleQuotes(String value) {
  final buffer = StringBuffer();
  for (var i = 0; i < value.length; i++) {
    final char = value[i];
    if (char == '\\' || char == '"' || char == r'$' || char == '`') {
      buffer.write('\\');
    }
    buffer.write(char);
  }
  return buffer.toString();
}

String _unescapeDoubleQuoted(String value) {
  if (!value.contains('\\')) {
    return value;
  }
  final buffer = StringBuffer();
  var i = 0;
  while (i < value.length) {
    final char = value[i];
    if (char == '\\' && i + 1 < value.length) {
      final next = value[i + 1];
      if (next == '\\' || next == '"' || next == r'$' || next == '`') {
        buffer.write(next);
        i += 2;
        continue;
      }
    }
    buffer.write(char);
    i++;
  }
  return buffer.toString();
}

String _stripOuterQuotes(String value) {
  if (value.length < 2) {
    return value;
  }
  final first = value[0];
  final last = value[value.length - 1];
  if (first == '"' && last == '"') {
    return _unescapeDoubleQuoted(value.substring(1, value.length - 1));
  }
  if (first == "'" && last == "'") {
    return value.substring(1, value.length - 1);
  }
  return value;
}
