import 'models.dart';

/// Mesin autocomplete offline.
///
/// Sumber saran:
/// 1. snippet bahasa (prioritas tinggi),
/// 2. tag / atribut HTML,
/// 3. kata kunci bahasa,
/// 4. simbol yang sudah ada di dalam dokumen.
class AutocompleteEngine {
  const AutocompleteEngine();

  static final RegExp _wordCharPattern = RegExp(r'[A-Za-z0-9_\-]');
  static final RegExp _symbolPattern = RegExp(r'[A-Za-z_$][A-Za-z0-9_$]{2,}');

  /// Prefix kata yang sedang diketik, tepat sebelum [cursor].
  String prefixAt(String text, int cursor) {
    var end = cursor.clamp(0, text.length).toInt();
    var start = end;
    while (start > 0 && _wordCharPattern.hasMatch(text[start - 1])) {
      start--;
    }
    return text.substring(start, end);
  }

  /// Posisi awal prefix di dalam teks.
  int prefixStart(String text, int cursor) =>
      cursor - prefixAt(text, cursor).length;

  static final RegExp _abbreviationPattern =
      RegExp(r'[A-Za-z0-9_.#>+*\[\]={}():!-]');

  /// Apakah [cursor] berada di dalam blok `<style>` / `<script>` HTML.
  ///
  /// Di dalam blok itu isinya CSS/JS, jadi Emmet HTML tidak relevan.
  bool inHtmlRawText(String text, int cursor) {
    final before =
        text.substring(0, cursor.clamp(0, text.length).toInt()).toLowerCase();
    bool inside(String open, String close) {
      return before.lastIndexOf(open) > before.lastIndexOf(close);
    }

    return inside('<style', '</style>') || inside('<script', '</script>');
  }

  /// Singkatan Emmet tepat sebelum kursor, misalnya `!`, `div.container`,
  /// atau `ul>li*3`.
  ///
  /// Mengembalikan string kosong kalau kursor berada di dalam tag
  /// (misalnya setelah `<div`) supaya autocomplete tag tidak terganggu.
  String abbreviationAt(String text, int cursor) {
    var end = cursor.clamp(0, text.length).toInt();
    var start = end;
    while (start > 0 && _abbreviationPattern.hasMatch(text[start - 1])) {
      start--;
    }
    if (start == end) {
      return '';
    }
    if (start > 0 && text[start - 1] == '<') {
      return '';
    }
    final abbreviation = text.substring(start, end);
    return abbreviation.length > 80 ? '' : abbreviation;
  }

  /// Teks snippet yang disisipkan dengan memperhatikan konteks.
  ///
  /// Kadang pengguna sudah mengetik awalan yang sama dengan isi snippet,
  /// misalnya `<div`, `@media`, `<?php`, atau `console.lo`. Bagian yang
  /// sudah ada tidak diulang supaya hasilnya bukan `<<div>` atau
  /// `console.console.log`.
  String contextualInsert({
    required String text,
    required int prefixStart,
    required CompletionItem item,
  }) {
    var insert = item.insertText;
    if (prefixStart <= 0) {
      return insert;
    }

    final lookbackStart = prefixStart > 10 ? prefixStart - 10 : 0;
    final before = text.substring(lookbackStart, prefixStart);

    for (var length = before.length; length > 0; length--) {
      final suffix = before.substring(before.length - length);
      if (insert.startsWith(suffix)) {
        insert = insert.substring(length);
        break;
      }
    }

    return insert;
  }

  List<CompletionItem> suggest({
    required String text,
    required int cursor,
    required LanguageSpec spec,
    required String languageId,
    int limit = 10,
  }) {
    final prefix = prefixAt(text, cursor);
    final minPrefix = (languageId == 'html' || languageId == 'css') ? 1 : 2;
    if (prefix.length < minPrefix) {
      return const <CompletionItem>[];
    }

    final lower = prefix.toLowerCase();
    final isHtml = languageId == 'html';
    final scope = isHtml ? _htmlScope(text, cursor) : _Scope.general;
    final start = cursor - prefix.length;

    // Saat mengetik selector CSS (`.kelas` atau `#id`), snippet deklarasi
    // seperti `display: flex` tidak masuk akal untuk disarankan.
    final cssSelector = (languageId == 'css' || languageId == 'scss') &&
        start > 0 &&
        (text[start - 1] == '.' || text[start - 1] == '#');

    final candidates = <String, _Candidate>{};

    void add(CompletionItem item, int baseScore) {
      final label = item.label;
      final normalized = label.toLowerCase();
      int score;
      if (normalized == lower) {
        score = baseScore + 120;
      } else if (normalized.startsWith(lower)) {
        score = baseScore +
            80 -
            (normalized.length - lower.length).clamp(0, 40).toInt();
      } else if (normalized.contains(lower)) {
        score = baseScore + 30;
      } else {
        return;
      }
      final existing = candidates[normalized];
      if (existing == null || existing.score < score) {
        candidates[normalized] = _Candidate(item, score);
      }
    }

    if (scope != _Scope.attribute) {
      for (final tag in spec.tags) {
        add(CompletionItem(label: tag, kind: CompletionKind.tag), 50);
      }
      for (final keyword in spec.keywords) {
        add(CompletionItem(label: keyword, kind: CompletionKind.keyword), 40);
      }
    }

    if (scope != _Scope.tag) {
      for (final attribute in spec.attributes) {
        add(
          CompletionItem(label: attribute, kind: CompletionKind.attribute),
          60,
        );
      }
    }

    for (final snippet in spec.snippets) {
      if (cssSelector) {
        continue;
      }
      add(snippet, 55);
    }

    if (prefix.length >= 2) {
      final source =
          text.length > 50000 ? text.substring(text.length - 50000) : text;
      for (final match in _symbolPattern.allMatches(source)) {
        final word = match.group(0);
        if (word == null || word == prefix) {
          continue;
        }
        add(CompletionItem(label: word, kind: CompletionKind.word), 5);
      }
    }

    final result = candidates.values.toList()
      ..sort((a, b) {
        final byScore = b.score.compareTo(a.score);
        if (byScore != 0) {
          return byScore;
        }
        return a.item.label.length.compareTo(b.item.label.length);
      });

    return result.take(limit).map((e) => e.item).toList(growable: false);
  }

  _Scope _htmlScope(String text, int cursor) {
    final open = text.lastIndexOf('<', cursor - 1);
    if (open < 0) {
      return _Scope.general;
    }
    final close = text.lastIndexOf('>', cursor - 1);
    if (close > open) {
      return _Scope.general;
    }
    final segment = text.substring(open + 1, cursor);
    if (segment.contains(' ') || segment.contains('\n')) {
      return _Scope.attribute;
    }
    return _Scope.tag;
  }
}

enum _Scope { general, tag, attribute }

class _Candidate {
  _Candidate(this.item, this.score);

  final CompletionItem item;
  final int score;
}
