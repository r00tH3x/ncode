import 'package:highlight/highlight_core.dart';
import 'package:highlight/languages/javascript.dart';
import 'package:highlight/languages/typescript.dart';

/// Mode highlight JSX/TSX.
///
/// `highlight` belum punya mode JSX/TSX bawaan dan sub-bahasa XML-nya tidak
/// didaftarkan oleh `flutter_code_editor`, jadi tag JSX ditambahkan sebagai
/// mode sendiri di depan mode JavaScript/TypeScript. Isi string, ekspresi
/// `{...}`, komentar, dan kata kunci tetap memakai mode bawaan.
final Mode jsxHighlightMode = _withJsx(javascript);
final Mode tsxHighlightMode = _withJsx(typescript);

Mode _copyMode(Mode base, {List<Mode?>? contains, String? illegal}) {
  return Mode(
    refs: base.refs,
    aliases: base.aliases,
    keywords: base.keywords,
    illegal: illegal ?? base.illegal,
    case_insensitive: base.case_insensitive,
    contains: contains ?? base.contains,
    variants: base.variants,
    starts: base.starts,
    className: base.className,
    begin: base.begin,
    beginKeywords: base.beginKeywords,
    end: base.end,
    lexemes: base.lexemes,
    endSameAsBegin: base.endSameAsBegin,
    endsParent: base.endsParent,
    endsWithParent: base.endsWithParent,
    relevance: base.relevance,
    subLanguage: base.subLanguage,
    excludeBegin: base.excludeBegin,
    excludeEnd: base.excludeEnd,
    skip: base.skip,
    returnBegin: base.returnBegin,
    returnEnd: base.returnEnd,
    self: base.self,
    disableAutodetect: base.disableAutodetect,
  );
}

Mode _withJsx(Mode base) {
  final stringMode = Mode(
    className: 'string',
    begin: '"',
    end: '"',
    contains: <Mode>[Mode(begin: r'\\[\s\S]', relevance: 0)],
  );
  final singleQuoteMode = Mode(
    className: 'string',
    begin: "'",
    end: "'",
    contains: <Mode>[Mode(begin: r'\\[\s\S]', relevance: 0)],
  );

  final tagMode = Mode(
    className: 'tag',
    begin: r'</?[A-Za-z_$][\w.$:-]*',
    end: r'/?>',
    relevance: 0,
    contains: <Mode>[
      stringMode,
      singleQuoteMode,
      Mode(
        className: 'subst',
        begin: r'\{',
        end: r'\}',
        contains: <Mode>[
          Mode(self: true),
          Mode(className: 'comment', begin: r'//', end: r'$'),
          Mode(className: 'comment', begin: r'/\*', end: r'\*/'),
          stringMode,
          singleQuoteMode,
        ],
      ),
      Mode(
        className: 'attr',
        begin: r'[A-Za-z_$][\w$:-]*',
        relevance: 0,
      ),
    ],
  );

  final fragmentMode = Mode(
    className: 'tag',
    begin: r'<>|</>',
    relevance: 0,
  );

  bool isXmlSubLanguage(Mode? mode) =>
      mode?.subLanguage?.contains('xml') == true;

  // Mode operator JavaScript punya sub-bahasa XML untuk JSX, tetapi
  // sub-bahasa itu tidak pernah terdaftar di Highlight milik
  // flutter_code_editor sehingga menelan tag JSX. Bersihkan supaya tag
  // ditangani oleh [tagMode].
  final baseContains = base.contains ?? const <Mode?>[];
  final cleaned = baseContains.map((mode) {
    final children = mode?.contains;
    if (children != null && children.any(isXmlSubLanguage)) {
      return _copyMode(
        mode!,
        contains: children.where((child) => !isXmlSubLanguage(child)).toList(),
      );
    }
    return mode;
  }).toList();

  // `illegal` bawaan JS menolak karakter seperti `#` yang sah sebagai teks
  // JSX; biarkan sebagai teks biasa daripada seluruh highlight gagal.
  return _copyMode(
    base,
    contains: <Mode?>[tagMode, fragmentMode, ...cleaned],
    illegal: '',
  );
}
