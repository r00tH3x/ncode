/// Pencocokan pola `.gitignore` sederhana tetapi mengikuti aturan Git yang
/// paling sering dipakai: komentar, negasi `!`, pola folder berakhiran `/`,
/// pola akar dengan `/` di depan, `*`, `?`, `[...]`, dan `**`.
///
/// Matcher ini murni (tanpa I/O) supaya mudah diuji dan dipakai pemindai
/// working tree. Aturan dari `.gitignore` induk ditambahkan lebih dulu,
/// lalu aturan folder yang lebih dalam, sehingga aturan terakhir yang cocok
/// yang menang — sama seperti Git.
library;

class GitIgnoreRule {
  GitIgnoreRule._({
    required this.baseDir,
    required this.negated,
    required this.directoryOnly,
    required this.matchBasename,
    required this.pattern,
    required this.regex,
  });

  /// Folder relatif terhadap akar repo tempat aturan ini ditulis (`''` untuk
  /// akar). Path yang diuji selalu relatif terhadap akar repo.
  final String baseDir;
  final bool negated;
  final bool directoryOnly;

  /// Pola tanpa `/` dicocokkan ke nama dasar (file/folder) di level mana pun
  /// di bawah [baseDir].
  final bool matchBasename;
  final String pattern;
  final RegExp regex;

  bool matches(String repoPath, {required bool isDirectory}) {
    if (directoryOnly && !isDirectory) {
      return false;
    }
    String relative;
    if (baseDir.isEmpty) {
      relative = repoPath;
    } else if (repoPath == baseDir) {
      relative = '';
    } else if (repoPath.startsWith('$baseDir/')) {
      relative = repoPath.substring(baseDir.length + 1);
    } else {
      return false;
    }
    if (relative.isEmpty) {
      return false;
    }
    if (matchBasename) {
      final name = relative.contains('/')
          ? relative.substring(relative.lastIndexOf('/') + 1)
          : relative;
      return regex.hasMatch(name);
    }
    return regex.hasMatch(relative);
  }
}

/// Kumpulan aturan gitignore yang sudah digabung sesuai urutan prioritas.
class GitIgnoreMatcher {
  const GitIgnoreMatcher(this.rules);

  const GitIgnoreMatcher.empty() : rules = const <GitIgnoreRule>[];

  final List<GitIgnoreRule> rules;

  bool get isEmpty => rules.isEmpty;

  /// Menambahkan isi file ignore di [baseDir] (relatif ke akar repo).
  GitIgnoreMatcher extend(String baseDir, String content) {
    final normalizedBase =
        baseDir.replaceAll('\\', '/').replaceAll(RegExp(r'^/+|/+$'), '');
    final added = parseGitIgnore(content, normalizedBase);
    if (added.isEmpty) {
      return this;
    }
    return GitIgnoreMatcher(<GitIgnoreRule>[...rules, ...added]);
  }

  /// Apakah [repoPath] diabaikan. Aturan terakhir yang cocok menentukan hasil,
  /// jadi `!pola` bisa memasukkan kembali file dari pola sebelumnya.
  bool isIgnored(String repoPath, {required bool isDirectory}) {
    if (rules.isEmpty) {
      return false;
    }
    final path = repoPath.replaceAll('\\', '/');
    var ignored = false;
    for (final rule in rules) {
      if (rule.matches(path, isDirectory: isDirectory)) {
        ignored = !rule.negated;
      }
    }
    return ignored;
  }
}

/// Mengubah isi satu file `.gitignore` menjadi daftar aturan.
List<GitIgnoreRule> parseGitIgnore(String content, String baseDir) {
  final rules = <GitIgnoreRule>[];
  final normalized = content.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  for (final rawLine in normalized.split('\n')) {
    final parsed = _parseLine(rawLine, baseDir);
    if (parsed != null) {
      rules.add(parsed);
    }
  }
  return rules;
}

GitIgnoreRule? _parseLine(String rawLine, String baseDir) {
  var line = rawLine;
  // Spasi di ujung diabaikan kecuali di-escape dengan backslash.
  line = _trimTrailingSpaces(line);
  if (line.isEmpty) {
    return null;
  }
  if (line.startsWith('#')) {
    return null;
  }
  var negated = false;
  if (line.startsWith('!')) {
    negated = true;
    line = line.substring(1);
  } else if (line.startsWith(r'\#') || line.startsWith(r'\!')) {
    line = line.substring(1);
  }
  if (line.isEmpty) {
    return null;
  }
  var directoryOnly = false;
  if (line.endsWith('/')) {
    directoryOnly = true;
    while (line.endsWith('/')) {
      line = line.substring(0, line.length - 1);
    }
  }
  var anchored = false;
  if (line.startsWith('/')) {
    anchored = true;
    line = line.substring(1);
  }
  if (line.isEmpty) {
    return null;
  }
  final hasSlash = line.contains('/');
  final regex = _globToRegExp(line);
  return GitIgnoreRule._(
    baseDir: baseDir,
    negated: negated,
    directoryOnly: directoryOnly,
    matchBasename: !hasSlash && !anchored,
    pattern: line,
    regex: regex,
  );
}

String _trimTrailingSpaces(String line) {
  var end = line.length;
  while (end > 0 && line[end - 1] == ' ') {
    // Hitung backslash sebelum spasi; kalau ganjil, spasi di-escape.
    var slashes = 0;
    var index = end - 2;
    while (index >= 0 && line[index] == r'\') {
      slashes++;
      index--;
    }
    if (slashes.isOdd) {
      break;
    }
    end--;
  }
  return line.substring(0, end);
}

RegExp _globToRegExp(String pattern) {
  final buffer = StringBuffer('^');
  var index = 0;
  while (index < pattern.length) {
    final char = pattern[index];
    if (char == r'\' && index + 1 < pattern.length) {
      buffer.write(RegExp.escape(pattern[index + 1]));
      index += 2;
      continue;
    }
    if (char == '*') {
      var stars = 1;
      while (index + stars < pattern.length && pattern[index + stars] == '*') {
        stars++;
      }
      final nextIsSlash =
          index + stars < pattern.length && pattern[index + stars] == '/';
      if (stars >= 2 && nextIsSlash) {
        // `**/` cocok dengan nol atau lebih folder.
        buffer.write('(?:.*/)?');
        index += stars + 1;
        continue;
      }
      if (stars >= 2) {
        buffer.write('.*');
        index += stars;
        continue;
      }
      buffer.write('[^/]*');
      index++;
      continue;
    }
    if (char == '?') {
      buffer.write('[^/]');
      index++;
      continue;
    }
    if (char == '[') {
      final parsedClass = _parseCharClass(pattern, index);
      if (parsedClass != null) {
        buffer.write(parsedClass.$1);
        index = parsedClass.$2;
        continue;
      }
      buffer.write(r'\[');
      index++;
      continue;
    }
    buffer.write(RegExp.escape(char));
    index++;
  }
  buffer.write(r'$');
  return RegExp(buffer.toString());
}

(String, int)? _parseCharClass(String pattern, int start) {
  var index = start + 1;
  if (index >= pattern.length) {
    return null;
  }
  final buffer = StringBuffer('[');
  if (pattern[index] == '!' || pattern[index] == '^') {
    buffer.write('^');
    index++;
  }
  var hasContent = false;
  while (index < pattern.length) {
    final char = pattern[index];
    if (char == ']' && hasContent) {
      buffer.write(']');
      return (buffer.toString(), index + 1);
    }
    if (char == r'\' && index + 1 < pattern.length) {
      buffer.write(RegExp.escape(pattern[index + 1]));
      index += 2;
      hasContent = true;
      continue;
    }
    if (char == ']' || char == '[' || char == '^') {
      buffer.write(r'\' + char);
    } else {
      buffer.write(char);
    }
    hasContent = true;
    index++;
  }
  return null;
}
