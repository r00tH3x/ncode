/// Parser tab stop snippet ala VS Code: `$1`, `${2:nama}`, `$0`.
///
/// Murni Dart supaya bisa diuji tanpa Flutter. Parser hanya mengubah teks
/// snippet menjadi teks biasa + daftar posisi; editor yang memilih tiap stop.
library;

/// Satu tab stop di dalam snippet.
class SnippetStop {
  const SnippetStop({
    required this.order,
    required this.offset,
    required this.length,
    required this.placeholder,
  });

  /// Urutan tab: 1..9 lebih dulu, lalu 0 sebagai akhir.
  final int order;

  /// Offset di dalam teks hasil [ParsedSnippet.text].
  final int offset;

  /// Panjang placeholder yang harus diseleksi (0 untuk stop kosong).
  final int length;

  /// Teks placeholder asli (kosong kalau stop tanpa placeholder).
  final String placeholder;
}

/// Hasil penguraian snippet.
class ParsedSnippet {
  const ParsedSnippet({
    required this.text,
    required this.stops,
    required this.hasMarkers,
  });

  /// Teks yang benar-benar disisipkan ke editor (tanpa penanda `$n`).
  final String text;

  /// Stop terurut sesuai urutan Tab.
  final List<SnippetStop> stops;

  /// Apakah snippet asli memakai penanda tab stop.
  final bool hasMarkers;
}

bool _isDigit(int code) => code >= 48 && code <= 57;

/// Mengurai snippet menjadi teks biasa dan daftar tab stop.
///
/// Mendukung `$0`, `$1`..`$9`, `${1:placeholder}`, dan `\$` untuk dolar
/// literal. Kalau tidak ada `$0`, stop akhir implisit ditambahkan di ujung
/// teks supaya Tab terakhir tetap berhenti di tempat yang wajar.
ParsedSnippet parseSnippet(String source) {
  final buffer = StringBuffer();
  final stops = <int, SnippetStop>{};
  var hasMarkers = false;
  var index = 0;

  while (index < source.length) {
    final char = source[index];

    if (char == r'\' &&
        index + 1 < source.length &&
        source[index + 1] == r'$') {
      buffer.write(r'$');
      index += 2;
      continue;
    }

    if (char != r'$') {
      buffer.write(char);
      index++;
      continue;
    }

    // $1 .. $9 (dan $0 sebagai akhir).
    if (index + 1 < source.length && _isDigit(source.codeUnitAt(index + 1))) {
      final order = int.parse(source[index + 1]);
      hasMarkers = true;
      stops.putIfAbsent(
        order,
        () => SnippetStop(
          order: order,
          offset: buffer.length,
          length: 0,
          placeholder: '',
        ),
      );
      index += 2;
      continue;
    }

    // ${1:placeholder} atau ${1}.
    if (index + 1 < source.length && source[index + 1] == '{') {
      final close = source.indexOf('}', index + 2);
      if (close > index + 2) {
        final inner = source.substring(index + 2, close);
        final colon = inner.indexOf(':');
        final orderText = colon < 0 ? inner : inner.substring(0, colon);
        final order = int.tryParse(orderText);
        if (order != null && order >= 0 && order <= 9) {
          final placeholder = colon < 0 ? '' : inner.substring(colon + 1);
          final offset = buffer.length;
          buffer.write(placeholder);
          hasMarkers = true;
          stops.putIfAbsent(
            order,
            () => SnippetStop(
              order: order,
              offset: offset,
              length: placeholder.length,
              placeholder: placeholder,
            ),
          );
          index = close + 1;
          continue;
        }
      }
    }

    // Dolar literal yang bukan penanda.
    buffer.write(char);
    index++;
  }

  if (!stops.containsKey(0)) {
    stops[0] = SnippetStop(
      order: 0,
      offset: buffer.length,
      length: 0,
      placeholder: '',
    );
  }

  final ordered = stops.values.toList(growable: false)
    ..sort((a, b) {
      if (a.order == 0 && b.order != 0) {
        return 1;
      }
      if (b.order == 0 && a.order != 0) {
        return -1;
      }
      return a.order.compareTo(b.order);
    });

  return ParsedSnippet(
    text: buffer.toString(),
    stops: ordered,
    hasMarkers: hasMarkers,
  );
}
