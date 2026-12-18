import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Pointer Git LFS yang dikenali dari isi file teks.
///
/// Pointer dikenali supaya file LFS bisa di-smudge/di-clean, diunggah saat
/// push, dan tetap diberi peringatan jelas kalau objek aslinya belum ada.
class GitLfsPointer {
  const GitLfsPointer({
    required this.version,
    required this.oid,
    required this.size,
    required this.raw,
  });

  /// Baris versi, biasanya `https://git-lfs.github.com/spec/v1`.
  final String version;

  /// OID lengkap, mis. `sha256:abcd...` (64 digit heksadesimal).
  final String oid;

  /// Ukuran objek asli dalam byte.
  final int size;

  /// Isi pointer asli (untuk diagnosis).
  final String raw;

  /// Algoritma OID tanpa awalan, mis. `sha256`.
  String get algorithm {
    final colon = oid.indexOf(':');
    return colon < 0 ? '' : oid.substring(0, colon);
  }

  /// Nilai heksadesimal OID tanpa awalan algoritma.
  String get digest {
    final colon = oid.indexOf(':');
    return colon < 0 ? oid : oid.substring(colon + 1);
  }

  /// Teks pointer kanonik untuk OID dan ukuran ini.
  String canonicalText() => buildGitLfsPointerText(digest, size);
}

/// Membuat teks pointer Git LFS standar (tiga baris, berakhiran newline).
String buildGitLfsPointerText(String digest, int size) {
  if (!isValidGitLfsDigest(digest) || size < 0) {
    throw ArgumentError('OID atau ukuran Git LFS tidak valid');
  }
  return 'version https://git-lfs.github.com/spec/v1\n'
      'oid sha256:$digest\n'
      'size $size\n';
}

final RegExp _lfsDigestPattern = RegExp(r'^[0-9a-f]{64}$');

/// Apakah [digest] berupa 64 digit heksadesimal SHA-256 huruf kecil.
bool isValidGitLfsDigest(String digest) => _lfsDigestPattern.hasMatch(digest);

/// Membuat objek pointer kanonik dari digest SHA-256 dan ukuran byte.
GitLfsPointer makeGitLfsPointer(String digest, int size) {
  final raw = buildGitLfsPointerText(digest, size);
  return GitLfsPointer(
    version: 'https://git-lfs.github.com/spec/v1',
    oid: 'sha256:$digest',
    size: size,
    raw: raw,
  );
}

/// Mengurai pointer dari byte mentah; `null` kalau bukan UTF-8/pointer sah.
GitLfsPointer? parseGitLfsPointerBytes(List<int> bytes) {
  if (bytes.isEmpty || bytes.length > kGitLfsPointerMaxBytes) {
    return null;
  }
  try {
    final text = utf8.decode(bytes);
    return parseGitLfsPointer(text);
  } on FormatException {
    return null;
  }
}

/// Satu aturan atribut Git untuk `filter=lfs`.
class GitLfsAttributeRule {
  const GitLfsAttributeRule({
    required this.baseDir,
    required this.matchBasename,
    required this.regex,
    required this.filterLfs,
  });

  /// Folder relatif terhadap akar repo tempat `.gitattributes` berada.
  final String baseDir;
  final bool matchBasename;
  final RegExp regex;

  /// `true` untuk `filter=lfs`, `false` untuk nilai/hapus filter lain,
  /// `null` kalau baris tidak menyentuh atribut `filter`.
  final bool? filterLfs;

  bool matches(String repoPath) {
    String relative;
    if (baseDir.isEmpty) {
      relative = repoPath;
    } else if (repoPath.startsWith('$baseDir/')) {
      relative = repoPath.substring(baseDir.length + 1);
    } else {
      return false;
    }
    if (relative.isEmpty) {
      return false;
    }
    if (matchBasename) {
      final slash = relative.lastIndexOf('/');
      final name = slash < 0 ? relative : relative.substring(slash + 1);
      return regex.hasMatch(name);
    }
    return regex.hasMatch(relative);
  }
}

/// Aturan `.gitattributes` yang sudah digabung dari akar ke subfolder.
class GitLfsAttributes {
  const GitLfsAttributes(this.rules);

  const GitLfsAttributes.empty() : rules = const <GitLfsAttributeRule>[];

  final List<GitLfsAttributeRule> rules;

  bool get isEmpty => rules.isEmpty;

  /// Apakah [path] (relatif ke akar repo) dikelola Git LFS.
  bool isLfsPath(String path) {
    if (rules.isEmpty) {
      return false;
    }
    final normalized = path.replaceAll('\\', '/');
    var lfs = false;
    for (final rule in rules) {
      if (rule.matches(normalized) && rule.filterLfs != null) {
        lfs = rule.filterLfs!;
      }
    }
    return lfs;
  }

  /// Mengurai beberapa file `.gitattributes` sekaligus.
  ///
  /// Kunci map adalah path file `.gitattributes` relatif terhadap akar repo
  /// (mis. `.gitattributes` atau `docs/.gitattributes`).
  factory GitLfsAttributes.fromFiles(Map<String, String> files) {
    final entries = files.entries.toList()
      ..sort((a, b) {
        final aDir = _attributeBaseDir(a.key);
        final bDir = _attributeBaseDir(b.key);
        final depthA = aDir.isEmpty ? 0 : '/'.allMatches(aDir).length + 1;
        final depthB = bDir.isEmpty ? 0 : '/'.allMatches(bDir).length + 1;
        final byDepth = depthA.compareTo(depthB);
        if (byDepth != 0) {
          return byDepth;
        }
        return a.key.compareTo(b.key);
      });
    final rules = <GitLfsAttributeRule>[];
    for (final entry in entries) {
      rules.addAll(
        parseGitLfsAttributes(entry.value, _attributeBaseDir(entry.key)),
      );
    }
    return GitLfsAttributes(rules);
  }
}

String _attributeBaseDir(String attributesPath) {
  final normalized = attributesPath.replaceAll('\\', '/');
  final slash = normalized.lastIndexOf('/');
  return slash < 0 ? '' : normalized.substring(0, slash);
}

/// Mengurai isi satu file `.gitattributes` untuk folder [baseDir].
List<GitLfsAttributeRule> parseGitLfsAttributes(
  String content,
  String baseDir,
) {
  final normalizedBase =
      baseDir.replaceAll('\\', '/').replaceAll(RegExp(r'^/+|/+$'), '');
  final rules = <GitLfsAttributeRule>[];
  final normalized = content.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  for (final rawLine in normalized.split('\n')) {
    final trimmed = rawLine.trim();
    if (trimmed.isEmpty || trimmed.startsWith('#')) {
      continue;
    }
    final tokens = _splitAttributeTokens(rawLine);
    if (tokens.length < 2) {
      continue;
    }
    var pattern = tokens.first;
    if (pattern.startsWith('"') &&
        pattern.endsWith('"') &&
        pattern.length >= 2) {
      pattern = pattern.substring(1, pattern.length - 1);
    }
    if (pattern.isEmpty) {
      continue;
    }
    bool? filterLfs;
    for (final token in tokens.skip(1)) {
      if (token == 'filter=lfs') {
        filterLfs = true;
      } else if (token == '-filter' ||
          token == '!filter' ||
          token == 'filter' ||
          token.startsWith('filter=')) {
        filterLfs = false;
      }
    }
    if (filterLfs == null) {
      continue;
    }
    var anchored = false;
    if (pattern.startsWith('/')) {
      anchored = true;
      pattern = pattern.substring(1);
    }
    if (pattern.isEmpty) {
      continue;
    }
    final hasSlash = pattern.contains('/');
    rules.add(
      GitLfsAttributeRule(
        baseDir: normalizedBase,
        matchBasename: !hasSlash && !anchored,
        regex: _attributeGlobToRegExp(pattern),
        filterLfs: filterLfs,
      ),
    );
  }
  return rules;
}

List<String> _splitAttributeTokens(String line) {
  final tokens = <String>[];
  final buffer = StringBuffer();
  var inQuotes = false;
  var escaped = false;
  var hasToken = false;
  void flush() {
    if (hasToken) {
      tokens.add(buffer.toString());
      buffer.clear();
      hasToken = false;
    }
  }

  for (var i = 0; i < line.length; i++) {
    final char = line[i];
    if (escaped) {
      // Spasi/kutip yang di-escape menjadi karakter literal; escape glob
      // (`\*`, `\?`, `\[`, `\\`) dipertahankan untuk parser pola.
      if (char == ' ' || char == '\t' || char == '"') {
        buffer.write(char);
      } else {
        buffer
          ..write(r'\')
          ..write(char);
      }
      escaped = false;
      hasToken = true;
      continue;
    }
    if (char == r'\') {
      escaped = true;
      hasToken = true;
      continue;
    }
    if (char == '"') {
      inQuotes = !inQuotes;
      hasToken = true;
      continue;
    }
    if (!inQuotes && (char == ' ' || char == '\t')) {
      flush();
      continue;
    }
    buffer.write(char);
    hasToken = true;
  }
  flush();
  return tokens;
}

RegExp _attributeGlobToRegExp(String pattern) {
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
      final parsedClass = _attributeCharClass(pattern, index);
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

(String, int)? _attributeCharClass(String pattern, int start) {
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

/// Batas ukuran pointer menurut spesifikasi Git LFS (1024 byte).
const int kGitLfsPointerMaxBytes = 1024;

final RegExp _lfsVersionPattern = RegExp(
  r'^https://git-lfs\.github\.com/spec/v[0-9]+$',
);

final RegExp _lfsOidPattern = RegExp(
  r'^sha256:[0-9a-f]{64}$',
);

final RegExp _lfsSizePattern = RegExp(r'^(0|[1-9][0-9]*)$');

/// Mengurai pointer Git LFS dari [text], atau `null` kalau bukan pointer sah.
///
/// Hanya menerima bentuk standar tiga baris (`version`, `oid`, `size`) dalam
/// batas 1024 byte, dengan OID `sha256` 64 digit huruf kecil. Baris kosong di
/// ujung dan CRLF ditoleransi.
GitLfsPointer? parseGitLfsPointer(String text) {
  if (text.isEmpty) {
    return null;
  }
  // Cek ukuran dalam byte tanpa encoding mahal untuk file besar.
  if (text.length > kGitLfsPointerMaxBytes) {
    return null;
  }
  final bytes = _utf8Length(text);
  if (bytes == null || bytes > kGitLfsPointerMaxBytes) {
    return null;
  }
  if (text.contains('\u0000')) {
    return null;
  }

  var normalized = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  while (normalized.endsWith('\n')) {
    normalized = normalized.substring(0, normalized.length - 1);
  }
  final lines = normalized.split('\n');
  if (lines.length != 3) {
    return null;
  }
  final versionLine = lines[0];
  final oidLine = lines[1];
  final sizeLine = lines[2];
  if (!versionLine.startsWith('version ')) {
    return null;
  }
  final version = versionLine.substring('version '.length).trim();
  if (!_lfsVersionPattern.hasMatch(version)) {
    return null;
  }
  if (!oidLine.startsWith('oid ')) {
    return null;
  }
  final oid = oidLine.substring('oid '.length).trim();
  if (!_lfsOidPattern.hasMatch(oid)) {
    return null;
  }
  if (!sizeLine.startsWith('size ')) {
    return null;
  }
  final rawSize = sizeLine.substring('size '.length).trim();
  if (!_lfsSizePattern.hasMatch(rawSize)) {
    return null;
  }
  final size = int.tryParse(rawSize);
  if (size == null || size < 0) {
    return null;
  }
  return GitLfsPointer(
    version: version,
    oid: oid,
    size: size,
    raw: text,
  );
}

/// Panjang UTF-8 sederhana, atau `null` kalau ada surrogate tidak valid.
int? _utf8Length(String text) {
  var length = 0;
  for (var i = 0; i < text.length; i++) {
    final unit = text.codeUnitAt(i);
    if (unit <= 0x7f) {
      length += 1;
    } else if (unit <= 0x7ff) {
      length += 2;
    } else if (unit >= 0xd800 && unit <= 0xdbff) {
      if (i + 1 >= text.length) {
        return null;
      }
      final next = text.codeUnitAt(i + 1);
      if (next < 0xdc00 || next > 0xdfff) {
        return null;
      }
      length += 4;
      i++;
    } else if (unit >= 0xdc00 && unit <= 0xdfff) {
      return null;
    } else {
      length += 3;
    }
  }
  return length;
}

/// Satu objek Git LFS yang dirujuk pointer.
class GitLfsObjectRef {
  const GitLfsObjectRef({required this.digest, required this.size});

  /// 64 digit heksadesimal SHA-256 tanpa awalan `sha256:`.
  final String digest;

  /// Ukuran objek asli dalam byte.
  final int size;

  String get oid => 'sha256:$digest';

  bool get isValid => isValidGitLfsDigest(digest) && size >= 0;

  Map<String, Object?> toJson() => <String, Object?>{
        'oid': oid,
        'size': size,
      };

  @override
  bool operator ==(Object other) {
    return other is GitLfsObjectRef &&
        other.digest == digest &&
        other.size == size;
  }

  @override
  int get hashCode => Object.hash(digest, size);

  @override
  String toString() => oid;
}

/// Penyimpanan objek Git LFS di `.git/lfs/objects/<2>/<2>/<oid>`.
///
/// Objek ditulis lewat file sementara lalu di-rename supaya file setengah jadi
/// tidak pernah dianggap objek LFS yang sah.
class GitLfsObjectStore {
  GitLfsObjectStore(this.rootPath);

  final String rootPath;

  String get lfsPath => '$rootPath/.git/lfs';

  String get objectsPath => '$lfsPath/objects';

  File fileFor(String digest) {
    if (!isValidGitLfsDigest(digest)) {
      throw ArgumentError.value(digest, 'digest', 'OID Git LFS tidak valid');
    }
    return File(
      '$objectsPath/${digest.substring(0, 2)}/${digest.substring(2, 4)}/$digest',
    );
  }

  /// Membaca objek kalau ada, ukurannya cocok, dan hash SHA-256-nya benar.
  Future<Uint8List?> readValid(GitLfsObjectRef ref) async {
    if (!ref.isValid) {
      return null;
    }
    final file = fileFor(ref.digest);
    if (!await file.exists()) {
      return null;
    }
    try {
      if (await file.length() != ref.size) {
        return null;
      }
      final bytes = await file.readAsBytes();
      if (sha256.convert(bytes).toString() != ref.digest) {
        return null;
      }
      return bytes;
    } catch (_) {
      return null;
    }
  }

  /// Apakah objek tersedia dan lolos verifikasi ukuran/hash.
  Future<bool> hasValid(GitLfsObjectRef ref) async {
    return await readValid(ref) != null;
  }

  /// Menulis objek yang sudah diverifikasi ke penyimpanan LFS.
  Future<void> writeVerified(GitLfsObjectRef ref, List<int> bytes) async {
    if (!ref.isValid) {
      throw ArgumentError('OID atau ukuran Git LFS tidak valid');
    }
    if (bytes.length != ref.size) {
      throw ArgumentError(
        'Ukuran objek LFS tidak cocok: ${bytes.length} != ${ref.size}',
      );
    }
    final digest = sha256.convert(bytes).toString();
    if (digest != ref.digest) {
      throw ArgumentError('Hash objek LFS tidak cocok dengan pointer');
    }
    await writeRaw(ref.digest, bytes);
  }

  /// Menulis byte objek tanpa verifikasi hash (pemanggil sudah menghitungnya).
  Future<void> writeRaw(String digest, List<int> bytes) async {
    final file = fileFor(digest);
    await file.parent.create(recursive: true);
    final temp = File(
      '${file.path}.tmp-$pid-${DateTime.now().microsecondsSinceEpoch}',
    );
    try {
      await temp.writeAsBytes(bytes, flush: true);
      if (await file.exists()) {
        await file.delete();
      }
      await temp.rename(file.path);
    } finally {
      if (await temp.exists()) {
        await temp.delete();
      }
    }
  }

  /// Menghapus objek LFS (dipakai saat pembersihan atau tes).
  Future<void> delete(String digest) async {
    final file = fileFor(digest);
    if (await file.exists()) {
      await file.delete();
    }
  }

  /// Semua digest objek yang ada di penyimpanan ini.
  Future<List<String>> listDigests() async {
    final directory = Directory(objectsPath);
    if (!await directory.exists()) {
      return const <String>[];
    }
    final digests = <String>[];
    await for (final entity in directory.list(recursive: true)) {
      if (entity is File) {
        final name = entity.path.split(Platform.pathSeparator).last;
        if (isValidGitLfsDigest(name)) {
          digests.add(name);
        }
      }
    }
    digests.sort();
    return digests;
  }
}
