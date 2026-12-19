/// Utilitas murni untuk penampil gambar/biner dan pengenalan format file.
///
/// Semua fungsi di sini tidak bergantung pada Flutter supaya mudah diuji.
library;

import 'dart:typed_data';

import 'language_registry.dart';

/// Jumlah byte per baris hex untuk layar lebar.
const int kBinaryBytesPerRow = 16;

/// Jumlah byte per baris hex untuk layar HP yang sempit.
const int kBinarySmallBytesPerRow = 8;

/// Lebar layar minimum agar 16 byte per baris tetap nyaman dibaca.
const double kBinaryWideBreakpoint = 620;

/// Ukuran satu halaman penampil biner.
const int kBinaryPageBytes = 4096;

/// Jumlah byte header yang dibaca untuk mengenali format file.
const int kBinaryHeaderBytes = 512;

/// Batas aman gambar raster yang dimuat ke memori.
const int kRasterImageViewerMaxBytes = 32 * 1024 * 1024;

/// Batas aman SVG yang dirender lewat WebView.
const int kSvgImageViewerMaxBytes = 4 * 1024 * 1024;

/// Ekstensi gambar raster yang bisa ditampilkan langsung oleh Flutter.
///
/// SVG ditangani terpisah lewat WebView karena berupa vektor/XML.
const Set<String> kRasterImageExtensions = <String>{
  'png',
  'jpg',
  'jpeg',
  'jfif',
  'gif',
  'webp',
  'bmp',
  'ico',
  'avif',
};

String _extensionOf(String path) {
  final name = path.split(RegExp(r'[/\\]')).last;
  final dot = name.lastIndexOf('.');
  if (dot < 0 || dot == name.length - 1) {
    return '';
  }
  return name.substring(dot + 1).toLowerCase();
}

/// True kalau [path] berekstensi `.svg`.
bool isSvgPath(String path) => _extensionOf(path) == 'svg';

/// True kalau [path] berekstensi gambar raster yang didukung penampil.
bool isRasterImagePath(String path) =>
    kRasterImageExtensions.contains(_extensionOf(path));

/// True kalau [path] sebaiknya dibuka di penampil gambar (termasuk SVG).
bool isImageViewerPath(String path) =>
    isRasterImagePath(path) || isSvgPath(path);

/// True kalau [path] sebaiknya dibuka di penampil biner heksadesimal.
///
/// Gambar punya penampil sendiri, sedangkan file teks (termasuk SVG) tetap
/// dibuka di editor.
bool isBinaryViewerPath(String path) =>
    isBinaryFile(path) && !isImageViewerPath(path);

/// Batas ukuran yang dipakai penampil gambar sesuai jenis filenya.
int maxImageViewerBytesForPath(String path) =>
    isSvgPath(path) ? kSvgImageViewerMaxBytes : kRasterImageViewerMaxBytes;

/// Label format gambar berdasarkan ekstensi (mis. `jpg` -> `JPEG`).
String imageFormatLabelForPath(String path) {
  final ext = _extensionOf(path);
  switch (ext) {
    case 'jpg':
    case 'jpeg':
    case 'jfif':
      return 'JPEG';
    case 'png':
      return 'PNG';
    case 'gif':
      return 'GIF';
    case 'webp':
      return 'WebP';
    case 'bmp':
      return 'BMP';
    case 'ico':
      return 'ICO';
    case 'avif':
      return 'AVIF';
    case 'svg':
      return 'SVG';
    case 'svgz':
      return 'SVGZ';
    default:
      return ext.toUpperCase();
  }
}

/// Lebar baris hex yang dipakai untuk lebar layar tertentu.
int binaryBytesPerRowForWidth(double width) => width >= kBinaryWideBreakpoint
    ? kBinaryBytesPerRow
    : kBinarySmallBytesPerRow;

/// Mendeteksi file biner dari byte NUL di bagian awal file.
///
/// File teks normal tidak memiliki byte `0x00`, sedangkan hampir semua format
/// biner memiliki NUL di header atau beberapa kilobita pertamanya.
bool looksBinaryBytes(List<int> bytes, {int limit = 8000}) {
  final end = bytes.length < limit ? bytes.length : limit;
  for (var index = 0; index < end; index++) {
    if (bytes[index] == 0) {
      return true;
    }
  }
  return false;
}

/// Label offset hex 8 digit (mis. `0000001A`).
String hexOffset(int offset) {
  final value = offset < 0 ? 0 : offset;
  return value.toRadixString(16).padLeft(8, '0').toUpperCase();
}

/// Satu baris hex dump: offset, kolom hex, dan kolom ASCII.
class BinaryRow {
  const BinaryRow({
    required this.offset,
    required this.hex,
    required this.ascii,
    required this.byteCount,
  });

  final int offset;

  /// Kolom hex dengan lebar tetap sesuai [bytesPerRow], termasuk spasi
  /// pengganti untuk byte yang tidak ada di baris terakhir.
  final String hex;

  /// Karakter printable; byte lain ditampilkan sebagai titik.
  final String ascii;

  final int byteCount;

  String get offsetLabel => hexOffset(offset);
}

/// Menyusun [bytes] menjadi baris-baris hex dump mulai [baseOffset].
List<BinaryRow> buildBinaryRows(
  Uint8List bytes, {
  required int baseOffset,
  int bytesPerRow = kBinaryBytesPerRow,
}) {
  if (bytesPerRow <= 0) {
    throw ArgumentError.value(bytesPerRow, 'bytesPerRow', 'harus > 0');
  }
  final rows = <BinaryRow>[];
  for (var rowStart = 0; rowStart < bytes.length; rowStart += bytesPerRow) {
    final remaining = bytes.length - rowStart;
    final count = remaining < bytesPerRow ? remaining : bytesPerRow;
    final hex = StringBuffer();
    final ascii = StringBuffer();
    for (var i = 0; i < bytesPerRow; i++) {
      if (i > 0) {
        // Kelompokkan 4 byte supaya kolom hex lebih mudah dibaca.
        hex.write(i % 4 == 0 ? '  ' : ' ');
      }
      if (i < count) {
        final value = bytes[rowStart + i];
        hex.write(value.toRadixString(16).padLeft(2, '0').toUpperCase());
        ascii.write(
          value >= 0x20 && value <= 0x7E ? String.fromCharCode(value) : '.',
        );
      } else {
        hex.write('  ');
      }
    }
    rows.add(
      BinaryRow(
        offset: baseOffset + rowStart,
        hex: hex.toString(),
        ascii: ascii.toString(),
        byteCount: count,
      ),
    );
  }
  return rows;
}

/// Teks hex dump siap tempel (dipakai tombol salin halaman).
String binaryDumpText(
  Uint8List bytes, {
  required int baseOffset,
  int bytesPerRow = kBinaryBytesPerRow,
}) {
  final buffer = StringBuffer();
  for (final row in buildBinaryRows(
    bytes,
    baseOffset: baseOffset,
    bytesPerRow: bytesPerRow,
  )) {
    buffer
      ..write(row.offsetLabel)
      ..write('  ')
      ..write(row.hex.trimRight())
      ..write('  ')
      ..writeln(row.ascii);
  }
  return buffer.toString();
}

/// Satu halaman byte yang ditampilkan penampil biner.
class BinaryPage {
  const BinaryPage({
    required this.start,
    required this.end,
    required this.totalBytes,
  });

  /// Offset byte pertama halaman.
  final int start;

  /// Offset byte setelah byte terakhir halaman (eksklusif).
  final int end;

  /// Ukuran total file.
  final int totalBytes;

  int get length => end > start ? end - start : 0;

  bool get isEmpty => length == 0;

  bool get hasPrevious => start > 0;

  bool get hasNext => end < totalBytes;

  int get lastByteOffset => isEmpty ? start : end - 1;
}

/// Menghitung halaman yang memuat [offset].
///
/// Halaman selalu disejajarkan ke kelipatan [pageBytes] agar tombol
/// sebelumnya/berikutnya konsisten. Offset di luar file dijepit ke halaman
/// terakhir (atau file kosong).
BinaryPage binaryPageAt(
  int offset,
  int totalBytes, {
  int pageBytes = kBinaryPageBytes,
}) {
  if (pageBytes <= 0) {
    throw ArgumentError.value(pageBytes, 'pageBytes', 'harus > 0');
  }
  if (totalBytes <= 0) {
    return const BinaryPage(start: 0, end: 0, totalBytes: 0);
  }
  var clamped = offset;
  if (clamped < 0) {
    clamped = 0;
  } else if (clamped >= totalBytes) {
    clamped = totalBytes - 1;
  }
  final start = (clamped ~/ pageBytes) * pageBytes;
  final next = start + pageBytes;
  final end = next > totalBytes ? totalBytes : next;
  return BinaryPage(start: start, end: end, totalBytes: totalBytes);
}

/// Membaca offset byte dari input desimal (`4096`) atau heksadesimal
/// (`0x1000`). Mengembalikan `null` kalau input tidak valid.
int? parseByteOffset(String input) {
  var text = input.trim().replaceAll('_', '').replaceAll(' ', '');
  if (text.isEmpty || text.startsWith('-') || text.startsWith('+')) {
    return null;
  }
  var radix = 10;
  if (text.startsWith('0x') || text.startsWith('0X')) {
    radix = 16;
    text = text.substring(2);
  }
  if (text.isEmpty) {
    return null;
  }
  final value = int.tryParse(text, radix: radix);
  if (value == null || value < 0) {
    return null;
  }
  return value;
}

/// Nama format singkat hasil deteksi header file.
class BinaryFormatInfo {
  const BinaryFormatInfo(this.label, {this.isImage = false});

  final String label;

  /// True kalau formatnya gambar yang bisa dicoba dibuka penampil gambar.
  final bool isImage;
}

/// Label format dari header file, atau ekstensi bila header tidak dikenali.
String binaryFormatLabelForPath(String path, Uint8List header) {
  final detected = detectBinaryFormat(header, path: path);
  if (detected != null) {
    return detected.label;
  }
  return imageFormatLabelForPath(path);
}

bool _hasBytes(Uint8List bytes, List<int> signature, [int offset = 0]) {
  if (offset < 0 || bytes.length < offset + signature.length) {
    return false;
  }
  for (var i = 0; i < signature.length; i++) {
    if (bytes[offset + i] != signature[i]) {
      return false;
    }
  }
  return true;
}

bool _hasAscii(Uint8List bytes, String text, [int offset = 0]) {
  if (offset < 0 || bytes.length < offset + text.length) {
    return false;
  }
  for (var i = 0; i < text.length; i++) {
    if (bytes[offset + i] != text.codeUnitAt(i)) {
      return false;
    }
  }
  return true;
}

/// Mengenali format file populer dari beberapa byte header.
///
/// [path] hanya dipakai untuk memperjelas varian yang berbagi signature
/// (mis. APK vs ZIP, WebM vs MKV, MOV vs MP4).
BinaryFormatInfo? detectBinaryFormat(Uint8List bytes, {String path = ''}) {
  final ext = _extensionOf(path);

  if (_hasBytes(
    bytes,
    const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A],
  )) {
    return const BinaryFormatInfo('PNG', isImage: true);
  }
  if (_hasBytes(bytes, const [0xFF, 0xD8, 0xFF])) {
    return const BinaryFormatInfo('JPEG', isImage: true);
  }
  if (_hasAscii(bytes, 'GIF87a') || _hasAscii(bytes, 'GIF89a')) {
    return const BinaryFormatInfo('GIF', isImage: true);
  }
  if (_hasAscii(bytes, 'RIFF') && _hasAscii(bytes, 'WEBP', 8)) {
    return const BinaryFormatInfo('WebP', isImage: true);
  }
  if (_hasAscii(bytes, 'RIFF') && _hasAscii(bytes, 'WAVE', 8)) {
    return const BinaryFormatInfo('WAV');
  }
  if (_hasBytes(bytes, const [0x00, 0x00, 0x01, 0x00])) {
    return const BinaryFormatInfo('ICO', isImage: true);
  }
  if (_hasAscii(bytes, 'BM') &&
      bytes.length >= 14 &&
      bytes[6] == 0 &&
      bytes[7] == 0 &&
      bytes[8] == 0 &&
      bytes[9] == 0) {
    return const BinaryFormatInfo('BMP', isImage: true);
  }
  if (_hasAscii(bytes, 'ftyp', 4) && bytes.length >= 12) {
    final brand = String.fromCharCodes(bytes.sublist(8, 12)).toLowerCase();
    if (brand == 'avif' || brand == 'avis') {
      return const BinaryFormatInfo('AVIF', isImage: true);
    }
    if (const <String>{'heic', 'heix', 'hevc', 'hevx', 'mif1', 'msf1'}
        .contains(brand)) {
      return const BinaryFormatInfo('HEIC');
    }
    if (ext == 'mov') {
      return const BinaryFormatInfo('MOV');
    }
    if (ext == 'm4a') {
      return const BinaryFormatInfo('M4A');
    }
    return const BinaryFormatInfo('MP4');
  }
  if (_hasAscii(bytes, '%PDF-')) {
    return const BinaryFormatInfo('PDF');
  }
  if (_hasBytes(bytes, const [0x50, 0x4B]) && bytes.length >= 4) {
    final b2 = bytes[2];
    final b3 = bytes[3];
    final zipRecord = (b2 == 0x03 && b3 == 0x04) ||
        (b2 == 0x05 && b3 == 0x06) ||
        (b2 == 0x07 && b3 == 0x08);
    if (zipRecord) {
      const namedZipTypes = <String, String>{
        'apk': 'APK',
        'aab': 'AAB',
        'jar': 'JAR',
        'docx': 'DOCX',
        'xlsx': 'XLSX',
        'pptx': 'PPTX',
        'epub': 'EPUB',
      };
      return BinaryFormatInfo(namedZipTypes[ext] ?? 'ZIP');
    }
  }
  if (_hasBytes(bytes, const [0x1F, 0x8B])) {
    return const BinaryFormatInfo('GZIP');
  }
  if (_hasAscii(bytes, 'BZh') &&
      bytes.length >= 4 &&
      bytes[3] >= 0x31 &&
      bytes[3] <= 0x39) {
    return const BinaryFormatInfo('BZIP2');
  }
  if (_hasBytes(bytes, const [0x37, 0x7A, 0xBC, 0xAF, 0x27, 0x1C])) {
    return const BinaryFormatInfo('7Z');
  }
  if (_hasAscii(bytes, 'Rar!') && _hasBytes(bytes, const [0x1A, 0x07], 4)) {
    return const BinaryFormatInfo('RAR');
  }
  if (_hasAscii(bytes, 'SQLite format 3\u0000')) {
    return const BinaryFormatInfo('SQLite');
  }
  if (_hasBytes(bytes, const [0x7F, 0x45, 0x4C, 0x46])) {
    return const BinaryFormatInfo('ELF');
  }
  if (_hasAscii(bytes, 'dex\n')) {
    return const BinaryFormatInfo('DEX');
  }
  if (_hasBytes(bytes, const [0xCA, 0xFE, 0xBA, 0xBE])) {
    return const BinaryFormatInfo('Class Java');
  }
  if (_hasBytes(bytes, const [0xFE, 0xED, 0xFA, 0xCE]) ||
      _hasBytes(bytes, const [0xFE, 0xED, 0xFA, 0xCF]) ||
      _hasBytes(bytes, const [0xCE, 0xFA, 0xED, 0xFE]) ||
      _hasBytes(bytes, const [0xCF, 0xFA, 0xED, 0xFE])) {
    return const BinaryFormatInfo('Mach-O');
  }
  if (_hasAscii(bytes, 'MZ') &&
      bytes.length >= 64 &&
      (const <String>{'exe', 'dll', 'sys', 'com', 'scr'}.contains(ext) ||
          bytes.sublist(0, 64).contains(0))) {
    return const BinaryFormatInfo('PE/EXE');
  }
  if (_hasAscii(bytes, 'wOFF')) {
    return const BinaryFormatInfo('WOFF');
  }
  if (_hasAscii(bytes, 'wOF2')) {
    return const BinaryFormatInfo('WOFF2');
  }
  if (_hasBytes(bytes, const [0x00, 0x01, 0x00, 0x00]) ||
      ((ext == 'ttf' || ext == 'otf' || ext == 'ttc') &&
          (_hasAscii(bytes, 'OTTO') || _hasAscii(bytes, 'true')))) {
    return const BinaryFormatInfo('TTF/OTF');
  }
  if (_hasAscii(bytes, 'ID3') && bytes.length >= 10 && bytes[3] < 0x20) {
    return const BinaryFormatInfo('MP3');
  }
  if (_hasBytes(bytes, const [0xFF, 0xFB]) ||
      _hasBytes(bytes, const [0xFF, 0xF3]) ||
      _hasBytes(bytes, const [0xFF, 0xF2]) ||
      _hasBytes(bytes, const [0xFF, 0xFA])) {
    return const BinaryFormatInfo('MP3');
  }
  if (_hasAscii(bytes, 'OggS') && bytes.length >= 5 && bytes[4] == 0) {
    return const BinaryFormatInfo('OGG');
  }
  if (_hasAscii(bytes, 'fLaC')) {
    return const BinaryFormatInfo('FLAC');
  }
  if (_hasBytes(bytes, const [0x1A, 0x45, 0xDF, 0xA3])) {
    return BinaryFormatInfo(ext == 'webm' ? 'WebM' : 'MKV');
  }
  return null;
}
