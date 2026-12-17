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

/// Riwayat perintah dalam satu sesi terminal.
class TerminalHistory {
  TerminalHistory({this.maxEntries = 200});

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

String _stripOuterQuotes(String value) {
  if (value.length < 2) {
    return value;
  }
  final first = value[0];
  final last = value[value.length - 1];
  if ((first == '"' && last == '"') || (first == "'" && last == "'")) {
    return value.substring(1, value.length - 1);
  }
  return value;
}
