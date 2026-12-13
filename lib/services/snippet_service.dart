import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Snippet buatan pengguna.
class UserSnippet {
  const UserSnippet({
    required this.id,
    required this.label,
    required this.body,
    this.description = '',
    this.languageId = 'any',
  });

  final String id;

  /// Kata kunci yang diketik untuk memunculkan snippet.
  final String label;
  final String body;
  final String description;

  /// `any` berarti berlaku di semua bahasa.
  final String languageId;

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'label': label,
        'body': body,
        'description': description,
        'languageId': languageId,
      };

  factory UserSnippet.fromJson(Map<String, Object?> json) {
    return UserSnippet(
      id: (json['id'] as String?) ?? '',
      label: (json['label'] as String?) ?? '',
      body: (json['body'] as String?) ?? '',
      description: (json['description'] as String?) ?? '',
      languageId: (json['languageId'] as String?) ?? 'any',
    );
  }
}

/// Menyimpan snippet pengguna di SharedPreferences.
class SnippetService extends ChangeNotifier {
  static const String _key = 'user_snippets_v1';

  SharedPreferences? _prefs;
  List<UserSnippet> _snippets = <UserSnippet>[];

  List<UserSnippet> get snippets => List<UserSnippet>.unmodifiable(_snippets);

  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    final raw = _prefs?.getString(_key);
    if (raw == null || raw.isEmpty) {
      return;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        return;
      }
      _snippets = decoded
          .whereType<Map>()
          .map(
            (entry) => UserSnippet.fromJson(
              entry.map((key, value) => MapEntry(key.toString(), value)),
            ),
          )
          .where(
              (snippet) => snippet.label.isNotEmpty && snippet.body.isNotEmpty)
          .toList();
    } catch (error) {
      debugPrint('Gagal membaca snippet: $error');
      _snippets = <UserSnippet>[];
    }
  }

  List<UserSnippet> forLanguage(String languageId) {
    return _snippets
        .where(
          (snippet) =>
              snippet.languageId == 'any' || snippet.languageId == languageId,
        )
        .toList(growable: false);
  }

  Future<void> add(UserSnippet snippet) async {
    _snippets = <UserSnippet>[..._snippets, snippet];
    notifyListeners();
    await _persist();
  }

  Future<void> update(UserSnippet snippet) async {
    final index = _snippets.indexWhere((item) => item.id == snippet.id);
    if (index < 0) {
      return add(snippet);
    }
    final next = List<UserSnippet>.of(_snippets);
    next[index] = snippet;
    _snippets = next;
    notifyListeners();
    await _persist();
  }

  Future<void> remove(String id) async {
    _snippets = _snippets.where((snippet) => snippet.id != id).toList();
    notifyListeners();
    await _persist();
  }

  Future<void> _persist() async {
    final encoded = jsonEncode(
      _snippets.map((snippet) => snippet.toJson()).toList(),
    );
    await _prefs?.setString(_key, encoded);
  }
}

String newSnippetId() => DateTime.now().microsecondsSinceEpoch.toString();
