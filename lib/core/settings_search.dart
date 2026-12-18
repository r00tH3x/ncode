/// Pencocokan sederhana untuk pencarian di layar Pengaturan.
///
/// Query dipecah per kata; semua kata harus muncul (tidak peka besar-kecil
/// huruf) di salah satu teks yang diberikan. Contoh: `"git lokal"` cocok
/// dengan entri yang punya teks `Git lokal` atau `Git lokal ...`.
bool settingsMatchesQuery(String query, Iterable<String> searchableTexts) {
  final tokens = query
      .toLowerCase()
      .split(RegExp(r'\s+'))
      .where((token) => token.isNotEmpty)
      .toList(growable: false);
  if (tokens.isEmpty) {
    return true;
  }
  final haystack = searchableTexts.join(' ').toLowerCase();
  for (final token in tokens) {
    if (!haystack.contains(token)) {
      return false;
    }
  }
  return true;
}
