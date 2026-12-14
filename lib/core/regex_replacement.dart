/// Mengisi placeholder grup pada teks penggantian regex.
library;

/// Mengganti `$0`, `$1`, `$2`, ... pada [template] dengan grup dari [match].
///
/// `$0` berarti seluruh kecocokan. Nomor grup yang tidak ada dibiarkan apa
/// adanya supaya pengguna tidak kehilangan teks yang diketik.
String expandRegexReplacement(Match match, String template) {
  return template.replaceAllMapped(RegExp(r'\$(\d+)'), (group) {
    final index = int.tryParse(group.group(1) ?? '');
    if (index == null) {
      return group.group(0) ?? '';
    }
    if (index == 0) {
      return match.group(0) ?? '';
    }
    if (index > match.groupCount) {
      return group.group(0) ?? '';
    }
    return match.group(index) ?? '';
  });
}
