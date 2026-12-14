import 'dart:io';

import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/i18n.dart';
import 'package:ncode/core/i18n_en.dart';

/// Mengubah escape Dart sederhana menjadi teks asli.
String unescapeDart(String raw) {
  final buffer = StringBuffer();
  for (var i = 0; i < raw.length; i++) {
    final char = raw[i];
    if (char != r'\' || i == raw.length - 1) {
      buffer.write(char);
      continue;
    }
    final next = raw[i + 1];
    switch (next) {
      case 'n':
        buffer.write('\n');
        i++;
        break;
      case 't':
        buffer.write('\t');
        i++;
        break;
      case r'$':
        buffer.write(r'$');
        i++;
        break;
      case "'":
        buffer.write("'");
        i++;
        break;
      case '"':
        buffer.write('"');
        i++;
        break;
      case r'\':
        buffer.write(r'\');
        i++;
        break;
      default:
        buffer.write(char);
    }
  }
  return buffer.toString();
}

/// Semua teks yang diterjemahkan lewat pemanggilan literal di `lib/`.
Set<String> collectSourceKeys() {
  // Literal bisa bersambung beberapa baris: 'bagian satu '
  // 'bagian dua'. Semuanya digabung sebelum dicek.
  final calls = <RegExp>[
    RegExp(r"\btr\(\s*((?:'(?:[^'\\]|\\.)*'\s*)+)"),
    RegExp(r"\btranslate\(\s*((?:'(?:[^'\\]|\\.)*'\s*)+)"),
    RegExp(r"\b_t\(\s*((?:'(?:[^'\\]|\\.)*'\s*)+)"),
  ];
  final literal = RegExp(r"'((?:[^'\\]|\\.)*)'");
  final keys = <String>{};
  final files = Directory('lib')
      .listSync(recursive: true)
      .whereType<File>()
      .where((file) => file.path.endsWith('.dart'));
  for (final file in files) {
    final text = file.readAsStringSync();
    for (final call in calls) {
      for (final match in call.allMatches(text)) {
        final joined = StringBuffer();
        for (final part in literal.allMatches(match.group(1)!)) {
          joined.write(unescapeDart(part.group(1)!));
        }
        keys.add(joined.toString());
      }
    }
  }
  return keys;
}

void main() {
  group('katalog terjemahan', () {
    test('semua teks yang dipakai punya terjemahan Inggris', () {
      final missing = <String>[];
      for (final key in collectSourceKeys()) {
        if (!kEnglishText.containsKey(key)) {
          missing.add(key);
        }
      }
      expect(
        missing,
        isEmpty,
        reason: 'Teks tanpa terjemahan:\n${missing.join('\n')}',
      );
    });

    test('tidak ada terjemahan kosong', () {
      final empty = kEnglishText.entries
          .where((entry) => entry.value.trim().isEmpty)
          .map((entry) => entry.key)
          .toList();
      expect(empty, isEmpty, reason: 'Terjemahan kosong: ${empty.join(', ')}');
    });
  });

  group('resolveLanguageCode', () {
    test('preferensi eksplisit menang', () {
      expect(resolveLanguageCode('id', const Locale('en')), 'id');
      expect(resolveLanguageCode('en', const Locale('id')), 'en');
    });

    test('mengikuti bahasa perangkat kalau didukung', () {
      expect(resolveLanguageCode('system', const Locale('id')), 'id');
      expect(resolveLanguageCode('system', const Locale('in')), 'id');
      expect(resolveLanguageCode('system', const Locale('en', 'US')), 'en');
      expect(resolveLanguageCode('system', const Locale('id', 'ID')), 'id');
    });

    test('bahasa tak dikenal jatuh ke Inggris', () {
      expect(resolveLanguageCode('system', const Locale('ar')), 'en');
      expect(resolveLanguageCode('system', const Locale('ja', 'JP')), 'en');
      expect(resolveLanguageCode('system', null), 'en');
    });

    test('nilai aneh dianggap ikut sistem', () {
      expect(resolveLanguageCode('fr', const Locale('id')), 'id');
      expect(resolveLanguageCode('', const Locale('en')), 'en');
    });
  });

  group('AppStrings', () {
    test('bahasa Indonesia memakai teks asli', () {
      const strings = AppStrings('id');
      expect(strings.translate('Pengaturan'), 'Pengaturan');
      expect(strings.isIndonesian, isTrue);
      expect(strings.locale.languageCode, 'id');
    });

    test('bahasa Inggris memakai katalog dan fallback', () {
      const strings = AppStrings('en');
      expect(strings.translate('Pengaturan'), 'Settings');
      expect(strings.translate('Teks yang belum diterjemahkan'),
          'Teks yang belum diterjemahkan');
      expect(strings.isIndonesian, isFalse);
    });

    test('placeholder diisi', () {
      const strings = AppStrings('en');
      expect(
        strings.translate('Versi {version}', {'version': '2.0'}),
        'Version 2.0',
      );
      const indonesian = AppStrings('id');
      expect(
        indonesian.translate('Baris {line}, kolom {column}', {
          'line': 3,
          'column': 7,
        }),
        'Baris 3, kolom 7',
      );
    });

    test('placeholder berulang ikut terisi semua', () {
      const strings = AppStrings('en');
      expect(
        strings.translate('{a} dan {a}', {'a': 'x'}),
        'x dan x',
      );
    });

    test('nama bahasa tersedia', () {
      expect(languageName('id'), 'Bahasa Indonesia');
      expect(languageName('en'), 'English');
      expect(languageName('system'), 'Ikuti sistem');
      expect(kSupportedLanguages, containsAll(<String>['id', 'en']));
    });
  });
}
