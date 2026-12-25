/// Hasil parse header `Range` untuk satu file.
enum HttpRangeKind {
  /// Tidak ada header (atau kosong): kirim seluruh file dengan status 200.
  none,

  /// Header bukan byte range atau formatnya tidak kami dukung (mis. multi
  /// range): abaikan dan kirim seluruh file dengan status 200.
  ignored,

  /// Rentang valid: kirim 206 Partial Content untuk byte [start]..[end].
  partial,

  /// Rentang valid secara sintaks tetapi di luar ukuran file: kirim 416.
  unsatisfiable,
}

/// Rentang byte inklusif yang sudah divalidasi terhadap ukuran file.
class HttpRangeResult {
  const HttpRangeResult._(this.kind, this.start, this.end);

  const HttpRangeResult.none() : this._(HttpRangeKind.none, null, null);
  const HttpRangeResult.ignored() : this._(HttpRangeKind.ignored, null, null);
  const HttpRangeResult.unsatisfiable()
      : this._(HttpRangeKind.unsatisfiable, null, null);
  const HttpRangeResult.partial(int start, int end)
      : this._(HttpRangeKind.partial, start, end);

  final HttpRangeKind kind;
  final int? start;
  final int? end;

  bool get isPartial => kind == HttpRangeKind.partial;
  bool get isUnsatisfiable => kind == HttpRangeKind.unsatisfiable;

  int get length {
    if (!isPartial) {
      return 0;
    }
    return end! - start! + 1;
  }
}

/// Parse header `Range` (hanya dukungan satu rentang `bytes=...`).
///
/// - `bytes=0-99` → byte 0 sampai 99 (ujung di-clamp ke ukuran file)
/// - `bytes=100-` → byte 100 sampai akhir file
/// - `bytes=-50` → 50 byte terakhir
///
/// Format yang tidak dikenali diabaikan supaya klien tetap mendapat file
/// utuh (status 200), sedangkan rentang yang valid tapi di luar file
/// menghasilkan [HttpRangeKind.unsatisfiable] (status 416).
HttpRangeResult parseHttpRange(String? header, int size) {
  final raw = header?.trim() ?? '';
  if (raw.isEmpty) {
    return const HttpRangeResult.none();
  }
  if (size < 0) {
    return const HttpRangeResult.unsatisfiable();
  }
  if (!raw.toLowerCase().startsWith('bytes=')) {
    return const HttpRangeResult.ignored();
  }
  final spec = raw.substring(6).trim();
  if (spec.isEmpty || spec.contains(',')) {
    return const HttpRangeResult.ignored();
  }
  final dash = spec.indexOf('-');
  if (dash < 0) {
    return const HttpRangeResult.ignored();
  }
  final startText = spec.substring(0, dash).trim();
  final endText = spec.substring(dash + 1).trim();
  if (startText.isEmpty && endText.isEmpty) {
    return const HttpRangeResult.ignored();
  }

  if (startText.isEmpty) {
    final suffix = int.tryParse(endText);
    if (suffix == null || suffix < 0) {
      return const HttpRangeResult.ignored();
    }
    if (suffix == 0 || size == 0) {
      return const HttpRangeResult.unsatisfiable();
    }
    final start = size - suffix < 0 ? 0 : size - suffix;
    return HttpRangeResult.partial(start, size - 1);
  }

  final start = int.tryParse(startText);
  if (start == null || start < 0) {
    return const HttpRangeResult.ignored();
  }
  int end;
  if (endText.isEmpty) {
    end = size - 1;
  } else {
    final parsedEnd = int.tryParse(endText);
    if (parsedEnd == null || parsedEnd < 0) {
      return const HttpRangeResult.ignored();
    }
    end = parsedEnd;
  }
  if (size == 0 || start >= size || end < start) {
    return const HttpRangeResult.unsatisfiable();
  }
  final clampedEnd = end >= size ? size - 1 : end;
  return HttpRangeResult.partial(start, clampedEnd);
}
