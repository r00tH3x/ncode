import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/http_environment.dart';

/// Menyimpan environment HTTP di preferensi privat aplikasi.
///
/// Nilai rahasia tidak ikut file proyek. Penyimpanan memakai SharedPreferences
/// (privat untuk aplikasi ini), belum memakai keystore perangkat.
class HttpEnvironmentService extends ChangeNotifier {
  static const String _environmentsKey = 'http_environments_v1';
  static const String _activeKey = 'http_active_environment_v1';

  SharedPreferences? _prefs;
  List<HttpEnvironment> _environments = const <HttpEnvironment>[];
  String? _activeId;
  bool _loaded = false;

  List<HttpEnvironment> get environments =>
      List<HttpEnvironment>.unmodifiable(_environments);

  String? get activeId => _activeId;

  bool get isLoaded => _loaded;

  HttpEnvironment? get active {
    final id = _activeId;
    if (id == null) {
      return null;
    }
    for (final environment in _environments) {
      if (environment.id == id) {
        return environment;
      }
    }
    return null;
  }

  Map<String, String> get activeVariables =>
      active?.asMap ?? const <String, String>{};

  List<String> get activeSecrets => active?.secretValues ?? const <String>[];

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _prefs = prefs;

    final stored = prefs.getString(_environmentsKey);
    if (stored == null) {
      _environments = defaultHttpEnvironments();
      _activeId = _environments.first.id;
      await _persist();
    } else {
      _environments = decodeHttpEnvironments(stored);
      _activeId = prefs.getString(_activeKey);
      if (_activeId != null &&
          !_environments.any((environment) => environment.id == _activeId)) {
        _activeId = null;
      }
    }

    _loaded = true;
    notifyListeners();
  }

  Future<void> setActive(String? id) async {
    if (id != null &&
        !_environments.any((environment) => environment.id == id)) {
      return;
    }
    if (_activeId == id) {
      return;
    }
    _activeId = id;
    notifyListeners();
    final prefs = _prefs;
    if (prefs == null) {
      return;
    }
    if (id == null) {
      await prefs.remove(_activeKey);
    } else {
      await prefs.setString(_activeKey, id);
    }
  }

  Future<void> save(HttpEnvironment environment) async {
    final index = _environments.indexWhere(
      (item) => item.id == environment.id,
    );
    final next = List<HttpEnvironment>.of(_environments);
    if (index >= 0) {
      next[index] = environment;
    } else {
      next.add(environment);
    }
    _environments = next;
    _activeId ??= environment.id;
    notifyListeners();
    await _persist();
  }

  Future<void> remove(String id) async {
    final next =
        _environments.where((environment) => environment.id != id).toList();
    if (next.length == _environments.length) {
      return;
    }
    _environments = next;
    if (_activeId == id) {
      _activeId = null;
    }
    notifyListeners();
    await _persist();
    final prefs = _prefs;
    if (_activeId == null && prefs != null) {
      await prefs.remove(_activeKey);
    }
  }

  /// Menambahkan environment contoh yang belum ada (dev/staging/prod).
  Future<void> addDefaults() async {
    final defaults = defaultHttpEnvironments();
    final next = List<HttpEnvironment>.of(_environments);
    var added = false;
    for (final environment in defaults) {
      if (!next.any((item) => item.id == environment.id)) {
        next.add(environment);
        added = true;
      }
    }
    if (!added) {
      return;
    }
    _environments = next;
    _activeId ??= next.first.id;
    notifyListeners();
    await _persist();
  }

  Future<void> _persist() async {
    final prefs = _prefs;
    if (prefs == null) {
      return;
    }
    await prefs.setString(
      _environmentsKey,
      encodeHttpEnvironments(_environments),
    );
    final id = _activeId;
    if (id == null) {
      await prefs.remove(_activeKey);
    } else {
      await prefs.setString(_activeKey, id);
    }
  }
}
