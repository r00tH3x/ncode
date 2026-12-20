/// Jenis saran yang muncul di bar autocomplete.
enum CompletionKind {
  keyword,
  tag,
  attribute,
  snippet,
  word,
  property,
  symbol,
  file,
  selector,
}

/// Satu saran autocomplete.
class CompletionItem {
  const CompletionItem({
    required this.label,
    this.insert,
    this.replaceStart,
    this.detail,
    this.kind = CompletionKind.keyword,
  });

  /// Teks yang ditampilkan di bar dan dipakai untuk mencocokkan prefix.
  final String label;

  /// Teks yang benar-benar disisipkan. Kalau null, pakai [label].
  ///
  /// Gunakan penanda `$0` untuk posisi kursor setelah disisipkan.
  final String? insert;

  /// Kalau diisi, teks mulai dari offset ini sampai kursor diganti.
  ///
  /// Dipakai Emmet: saat mengetik `div.container`, yang diganti adalah seluruh
  /// singkatan, bukan hanya kata terakhir sebelum kursor.
  final int? replaceStart;

  /// Keterangan singkat (opsional).
  final String? detail;

  final CompletionKind kind;

  String get insertText => insert ?? label;
}

/// Kumpulan kata kunci, tag, atribut, dan snippet untuk satu bahasa.
class LanguageSpec {
  const LanguageSpec({
    this.keywords = const [],
    this.tags = const [],
    this.attributes = const [],
    this.snippets = const [],
  });

  final List<String> keywords;
  final List<String> tags;
  final List<String> attributes;
  final List<CompletionItem> snippets;
}
