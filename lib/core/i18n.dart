import 'package:flutter/widgets.dart';

import 'i18n_en.dart';

/// Kode bahasa yang bisa dipilih pengguna.
const String kSystemLanguage = 'system';

/// Daftar bahasa yang tersedia di aplikasi.
const List<String> kSupportedLanguages = <String>['id', 'en'];

/// Nama bahasa untuk ditampilkan di Pengaturan.
String languageName(String code) {
  switch (code) {
    case 'id':
      return 'Bahasa Indonesia';
    case 'en':
      return 'English';
    default:
      return 'Ikuti sistem';
  }
}

/// Menentukan bahasa yang dipakai dari preferensi pengguna dan bahasa sistem.
///
/// Preferensi `system` mengikuti bahasa perangkat; kalau tidak didukung,
/// aplikasi memakai bahasa Inggris.
String resolveLanguageCode(String preference, Locale? systemLocale) {
  if (preference == 'id' || preference == 'en') {
    return preference;
  }
  final code = systemLocale?.languageCode.toLowerCase();
  if (code == 'id' || code == 'in') {
    return 'id';
  }
  return 'en';
}

/// Kumpulan teks antarmuka untuk satu bahasa.
///
/// Kunci terjemahan adalah teks Indonesianya sendiri, sehingga teks lama tetap
/// dipakai kalau terjemahan belum tersedia. Placeholder ditulis `{nama}` dan
/// diisi lewat [translate].
class AppStrings {
  const AppStrings(this.languageCode);

  final String languageCode;

  bool get isIndonesian => languageCode == 'id';

  /// Bahasa yang sedang aktif, dipakai kode yang tidak punya [BuildContext]
  /// (mis. service dan dialog bawaan sistem).
  static AppStrings _current = const AppStrings('id');

  static AppStrings get current => _current;

  static void use(AppStrings strings) {
    _current = strings;
  }

  Locale get locale => Locale(languageCode);

  static AppStrings of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppStringsScope>();
    return scope?.strings ?? const AppStrings('id');
  }

  String translate(String key, [Map<String, Object?>? args]) {
    var text = isIndonesian ? key : (kEnglishText[key] ?? key);
    if (args != null) {
      args.forEach((name, value) {
        text = text.replaceAll('{$name}', '$value');
      });
    }
    return text;
  }
}

/// Menyediakan [AppStrings] ke seluruh pohon widget.
class AppStringsScope extends InheritedWidget {
  const AppStringsScope({
    super.key,
    required this.strings,
    required super.child,
  });

  final AppStrings strings;

  @override
  bool updateShouldNotify(AppStringsScope oldWidget) {
    return oldWidget.strings.languageCode != strings.languageCode;
  }
}

extension AppStringsContext on BuildContext {
  /// Teks sesuai bahasa yang sedang dipakai.
  String tr(String key, [Map<String, Object?>? args]) {
    return AppStrings.of(this).translate(key, args);
  }

  AppStrings get strings => AppStrings.of(this);
}
