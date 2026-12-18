/// Pointer Git LFS yang dikenali dari isi file teks.
///
/// Ncode belum mengunduh atau mengunggah objek LFS. Pointer hanya dikenali
/// supaya editor dan diff bisa memberi peringatan jelas, bukan menampilkan
/// tiga baris metadata sebagai isi file biasa.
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
