import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/dev_server.dart';
import '../core/dev_server_config.dart';
import 'dev_server_foreground.dart';

/// Menyimpan profil Dev Server per proyek dan mengelola satu server aktif.
class DevServerService extends ChangeNotifier {
  static const String _projectsKey = 'dev_server_projects_v1';
  static const int maxLogEntries = 200;

  SharedPreferences? _prefs;
  Map<String, DevServerProjectProfiles> _projects =
      <String, DevServerProjectProfiles>{};

  DevServer? _server;
  String? _runningWorkspaceId;
  String? _runningProjectName;
  String? _runningProfileName;
  List<String> _origins = const <String>[];
  List<DevServerLogEntry> _logs = const <DevServerLogEntry>[];
  bool _starting = false;
  bool _disposed = false;

  bool get isRunning => _server?.isRunning ?? false;
  bool get isStarting => _starting;
  String? get runningWorkspaceId => _runningWorkspaceId;
  String? get runningProjectName => _runningProjectName;
  String? get runningProfileName => _runningProfileName;
  List<String> get origins => List<String>.unmodifiable(_origins);
  List<DevServerLogEntry> get logs =>
      List<DevServerLogEntry>.unmodifiable(_logs);

  DevServer? get server => _server;
  String? get localOrigin => _server?.localOrigin;
  bool get isSecure => _server?.isSecure ?? false;
  bool get exposesToNetwork => _server?.config.exposesToNetwork ?? false;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _prefs = prefs;
    _projects = decodeDevServerProjects(prefs.getString(_projectsKey));
    await DevServerForeground.instance.initialize(
      onNativeStop: () {
        stop();
      },
    );
  }

  DevServerProjectProfiles projectProfiles(String workspaceId) {
    return _projects[workspaceId] ?? DevServerProjectProfiles.defaults();
  }

  Future<void> saveProjectProfiles(
    String workspaceId,
    DevServerProjectProfiles profiles,
  ) async {
    _projects = <String, DevServerProjectProfiles>{
      ..._projects,
      workspaceId: profiles,
    };
    notifyListeners();
    await _persist();
  }

  /// Memulai server untuk proyek aktif. Server lain dihentikan dulu.
  Future<void> start({
    required String workspaceId,
    required String projectName,
    required String projectRoot,
    required DevServerProfile profile,
  }) async {
    if (_starting) {
      return;
    }
    _starting = true;
    _notify();
    try {
      await stop(notify: false);
      final server = DevServer(
        projectRoot: projectRoot,
        config: profile.config,
        onLog: _onLog,
      );
      _server = server;
      try {
        await server.start();
      } catch (_) {
        _server = null;
        rethrow;
      }
      _runningWorkspaceId = workspaceId;
      _runningProjectName = projectName;
      _runningProfileName = profile.name;
      _logs = const <DevServerLogEntry>[];
      _origins = await _computeOrigins(server);
      await DevServerForeground.instance.start(
        title: 'Ncode Dev Server · $projectName',
        text: '${profile.name} · ${_origins.first}',
      );
      _notify();
    } catch (_) {
      _server = null;
      _runningWorkspaceId = null;
      _runningProjectName = null;
      _runningProfileName = null;
      _origins = const <String>[];
      rethrow;
    } finally {
      _starting = false;
      _notify();
    }
  }

  Future<void> stop({bool notify = true}) async {
    final server = _server;
    _server = null;
    _runningWorkspaceId = null;
    _runningProjectName = null;
    _runningProfileName = null;
    _origins = const <String>[];
    if (notify) {
      _notify();
    }
    await DevServerForeground.instance.stop();
    if (server != null) {
      await server.stop();
    }
    if (notify) {
      _notify();
    }
  }

  void clearLogs() {
    if (_logs.isEmpty) {
      return;
    }
    _logs = const <DevServerLogEntry>[];
    _notify();
  }

  void _onLog(DevServerLogEntry entry) {
    if (_disposed) {
      return;
    }
    _logs = <DevServerLogEntry>[
      entry,
      ..._logs,
    ].take(maxLogEntries).toList(growable: false);
    _notify();
  }

  Future<List<String>> _computeOrigins(DevServer server) async {
    final origins = <String>[server.localOrigin];
    if (!server.config.exposesToNetwork) {
      return origins;
    }
    if (server.config.bindMode == DevServerBindMode.custom) {
      final custom = server.origin;
      if (!origins.contains(custom)) {
        origins.add(custom);
      }
      return origins;
    }
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
        includeLinkLocal: false,
      );
      for (final interface in interfaces) {
        for (final address in interface.addresses) {
          final url = '${server.scheme}://${address.address}:${server.port}';
          if (!origins.contains(url)) {
            origins.add(url);
          }
        }
      }
    } catch (_) {
      // Tetap tampilkan localhost kalau daftar antarmuka gagal dibaca.
    }
    return origins;
  }

  Future<void> _persist() async {
    final prefs = _prefs;
    if (prefs == null) {
      return;
    }
    await prefs.setString(_projectsKey, encodeDevServerProjects(_projects));
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
