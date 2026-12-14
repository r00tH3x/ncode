import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Preferensi pengguna yang disimpan di SharedPreferences.
class SettingsService extends ChangeNotifier {
  static const String _keyThemeMode = 'theme_mode';
  static const String _keyEditorTheme = 'editor_theme';
  static const String _keyFontSize = 'font_size';
  static const String _keyWordWrap = 'word_wrap';
  static const String _keyAutocomplete = 'autocomplete';
  static const String _keyLineNumbers = 'line_numbers';
  static const String _keyLanguage = 'language';

  SharedPreferences? _prefs;

  ThemeMode _themeMode = ThemeMode.dark;
  String _editorThemeId = 'monokai-sublime';
  double _fontSize = 14;
  bool _wordWrap = false;
  bool _showAutocomplete = true;
  bool _showLineNumbers = true;
  String _language = 'system';

  ThemeMode get themeMode => _themeMode;
  String get editorThemeId => _editorThemeId;
  double get fontSize => _fontSize;
  bool get wordWrap => _wordWrap;
  bool get showAutocomplete => _showAutocomplete;
  bool get showLineNumbers => _showLineNumbers;

  /// `system`, `id`, atau `en`.
  String get language => _language;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _prefs = prefs;

    switch (prefs.getString(_keyThemeMode)) {
      case 'light':
        _themeMode = ThemeMode.light;
        break;
      case 'system':
        _themeMode = ThemeMode.system;
        break;
      default:
        _themeMode = ThemeMode.dark;
    }

    _editorThemeId = prefs.getString(_keyEditorTheme) ?? 'monokai-sublime';
    _fontSize = prefs.getDouble(_keyFontSize) ?? 14;
    _wordWrap = prefs.getBool(_keyWordWrap) ?? false;
    _showAutocomplete = prefs.getBool(_keyAutocomplete) ?? true;
    _showLineNumbers = prefs.getBool(_keyLineNumbers) ?? true;

    final storedLanguage = prefs.getString(_keyLanguage);
    if (storedLanguage == 'id' || storedLanguage == 'en') {
      _language = storedLanguage!;
    } else {
      _language = 'system';
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (_themeMode == mode) {
      return;
    }
    _themeMode = mode;
    notifyListeners();
    await _prefs?.setString(_keyThemeMode, mode.name);
  }

  Future<void> setEditorTheme(String id) async {
    if (_editorThemeId == id) {
      return;
    }
    _editorThemeId = id;
    notifyListeners();
    await _prefs?.setString(_keyEditorTheme, id);
  }

  Future<void> setFontSize(double size) async {
    final clamped = size.clamp(10.0, 26.0).toDouble();
    if (_fontSize == clamped) {
      return;
    }
    _fontSize = clamped;
    notifyListeners();
    await _prefs?.setDouble(_keyFontSize, clamped);
  }

  Future<void> setWordWrap(bool value) async {
    if (_wordWrap == value) {
      return;
    }
    _wordWrap = value;
    notifyListeners();
    await _prefs?.setBool(_keyWordWrap, value);
  }

  Future<void> setAutocomplete(bool value) async {
    if (_showAutocomplete == value) {
      return;
    }
    _showAutocomplete = value;
    notifyListeners();
    await _prefs?.setBool(_keyAutocomplete, value);
  }

  Future<void> setLanguage(String value) async {
    final normalized = value == 'id' || value == 'en' ? value : 'system';
    if (_language == normalized) {
      return;
    }
    _language = normalized;
    notifyListeners();
    await _prefs?.setString(_keyLanguage, normalized);
  }

  Future<void> setLineNumbers(bool value) async {
    if (_showLineNumbers == value) {
      return;
    }
    _showLineNumbers = value;
    notifyListeners();
    await _prefs?.setBool(_keyLineNumbers, value);
  }
}
