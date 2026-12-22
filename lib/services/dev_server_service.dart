import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/dev_server.dart';
import '../core/dev_server_config.dart';
import '../core/node_runtime.dart';
import 'dev_server_foreground.dart';
import 'node_runtime_bridge.dart';

class _NodeStartSnapshot {
  const _NodeStartSnapshot({
    required this.workspaceId,
    required this.projectName,
    required this.profileName,
    required this.config,
    required this.localOrigin,
    required this.origins,
  });

  final String workspaceId;
  final String projectName;
  final String profileName;
  final DevServerConfig config;
  final String localOrigin;
  final List<String> origins;
}

/// Menyimpan profil Dev Server per proyek dan mengelola satu server aktif.
///
/// Server bisa berupa file statis Dart atau runtime Node.js tertanam.
class DevServerService extends ChangeNotifier {
  DevServerService({NodeRuntimeBridge? nodeBridge})
      : _nodeBridge = nodeBridge ?? NodeRuntimeBridge.instance;

  static const String _projectsKey = 'dev_server_projects_v1';
  static const int maxLogEntries = 200;

  final NodeRuntimeBridge _nodeBridge;

  SharedPreferences? _prefs;
  Map<String, DevServerProjectProfiles> _projects =
      <String, DevServerProjectProfiles>{};

  DevServer? _server;
  bool _nodeActive = false;
  DevServerRuntime? _runningRuntime;
  DevServerConfig? _runningConfig;
  DevServerRuntime _logRuntime = DevServerRuntime.staticFiles;
  String? _runningWorkspaceId;
  String? _runningProjectName;
  String? _runningProfileName;
  String? _nodeLocalOrigin;
  List<String> _origins = const <String>[];
  List<DevServerLogEntry> _logs = const <DevServerLogEntry>[];
  List<String> _nodeLogs = const <String>[];
  String _lastNodeLogsRaw = '';
  String? _lastNodeExitMessage;
  Map<String, Object?> _lastNodeExitArgs = const <String, Object?>{};
  Timer? _nodePollTimer;
  Timer? _nodeRecoveryTimer;
  bool _pollingNode = false;
  bool _pollingNodeRecovery = false;
  int _nodeRecoveryTicks = 0;
  _NodeStartSnapshot? _nodeStartSnapshot;
  bool _starting = false;
  bool _disposed = false;

  bool get isRunning => _nodeActive || (_server?.isRunning ?? false);
  bool get isStarting => _starting;
  String? get runningWorkspaceId => _runningWorkspaceId;
  String? get runningProjectName => _runningProjectName;
  String? get runningProfileName => _runningProfileName;
  DevServerRuntime? get runningRuntime => isRunning ? _runningRuntime : null;
  DevServerConfig? get runningConfig => _runningConfig;
  DevServerRuntime get logRuntime => _logRuntime;
  List<String> get origins => List<String>.unmodifiable(_origins);
  List<DevServerLogEntry> get logs =>
      List<DevServerLogEntry>.unmodifiable(_logs);
  List<String> get nodeLogs => List<String>.unmodifiable(_nodeLogs);
  String? get lastNodeExitMessage => _lastNodeExitMessage;
  Map<String, Object?> get lastNodeExitArgs =>
      Map<String, Object?>.unmodifiable(_lastNodeExitArgs);

  DevServer? get server => _server;
  String? get localOrigin {
    if (_nodeActive) {
      return _nodeLocalOrigin;
    }
    return _server?.localOrigin;
  }

  bool get isSecure => _server?.isSecure ?? false;
  bool get exposesToNetwork =>
      isRunning && (_runningConfig?.exposesToNetwork ?? false);

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _prefs = prefs;
    _projects = decodeDevServerProjects(prefs.getString(_projectsKey));
    await DevServerForeground.instance.initialize(
      onNativeStop: () {
        unawaited(stop());
      },
    );
    // Proses :node bisa tertinggal bila proses UI sempat dibunuh sistem.
    // Runtime tidak bisa disambungkan kembali ke profil, jadi hentikan saja.
    try {
      final status = await _nodeBridge.status();
      if (status.isAlive) {
        await _nodeBridge.stop();
      }
    } catch (_) {
      // Jembatan native belum siap; abaikan.
    }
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
    _cancelNodeRecovery();
    _notify();
    try {
      await stop(notify: false);
      if (profile.config.runsNode) {
        await _startNode(
          workspaceId: workspaceId,
          projectName: projectName,
          projectRoot: projectRoot,
          profile: profile,
        );
      } else {
        await _startStatic(
          workspaceId: workspaceId,
          projectName: projectName,
          projectRoot: projectRoot,
          profile: profile,
        );
      }
      _notify();
    } catch (_) {
      await _stopActiveQuietly();
      _resetRunningState(clearNodeExit: false);
      rethrow;
    } finally {
      _starting = false;
      _notify();
    }
  }

  Future<void> _startStatic({
    required String workspaceId,
    required String projectName,
    required String projectRoot,
    required DevServerProfile profile,
  }) async {
    _logRuntime = DevServerRuntime.staticFiles;
    _cancelNodeRecovery();
    _nodeStartSnapshot = null;
    _nodeLogs = const <String>[];
    _lastNodeLogsRaw = '';
    _lastNodeExitMessage = null;
    _lastNodeExitArgs = const <String, Object?>{};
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
    _runningRuntime = DevServerRuntime.staticFiles;
    _runningConfig = profile.config;
    _runningWorkspaceId = workspaceId;
    _runningProjectName = projectName;
    _runningProfileName = profile.name;
    _logs = const <DevServerLogEntry>[];
    _origins = await _computeStaticOrigins(server);
    await DevServerForeground.instance.start(
      title: 'Ncode Dev Server · $projectName',
      text: '${profile.name} · ${_origins.first}',
    );
  }

  Future<void> _startNode({
    required String workspaceId,
    required String projectName,
    required String projectRoot,
    required DevServerProfile profile,
  }) async {
    final config = profile.config;
    final plan = await buildNodeLaunchPlan(
      projectRoot: projectRoot,
      config: config,
    );
    _cancelNodeRecovery();
    _nodeStartSnapshot = null;
    _logRuntime = DevServerRuntime.node;
    _nodeLogs = const <String>[];
    _lastNodeLogsRaw = '';
    _lastNodeExitMessage = null;
    _lastNodeExitArgs = const <String, Object?>{};
    _nodeLocalOrigin = null;
    _origins = const <String>[];
    await _nodeBridge.clearLogs();
    _nodeActive = true;
    await _nodeBridge.start(
      plan: plan,
      projectName: projectName,
      profileName: profile.name,
      title: 'Ncode Dev Server · $projectName',
      text: 'Node.js · ${profile.name} · ${plan.localOrigin}',
    );
    _runningRuntime = DevServerRuntime.node;
    _runningConfig = config;
    _runningWorkspaceId = workspaceId;
    _runningProjectName = projectName;
    _runningProfileName = profile.name;
    _nodeLocalOrigin = plan.localOrigin;
    try {
      _origins = await _computeNodeOrigins(config);
    } catch (_) {
      _origins = <String>[plan.localOrigin];
    }
    _nodeStartSnapshot = _NodeStartSnapshot(
      workspaceId: workspaceId,
      projectName: projectName,
      profileName: profile.name,
      config: config,
      localOrigin: plan.localOrigin,
      origins: List<String>.unmodifiable(_origins),
    );
    _startNodePolling();
  }

  Future<void> stop({bool notify = true}) async {
    final server = _server;
    final wasNode = _nodeActive;
    _cancelNodePoll();
    _cancelNodeRecovery();
    _nodeStartSnapshot = null;
    _server = null;
    _resetRunningState(clearNodeExit: false);
    if (notify) {
      _notify();
    }
    await DevServerForeground.instance.stop();
    if (server != null) {
      await server.stop();
    }
    if (wasNode) {
      await _nodeBridge.stop();
      await _refreshNodeLogs();
    }
    if (notify) {
      _notify();
    }
  }

  Future<void> _stopActiveQuietly() async {
    final server = _server;
    final wasNode = _nodeActive;
    _cancelNodePoll();
    _cancelNodeRecovery();
    _nodeStartSnapshot = null;
    _server = null;
    _nodeActive = false;
    if (server != null) {
      try {
        await server.stop();
      } catch (_) {
        // Abaikan error saat membersihkan kegagalan start.
      }
    }
    if (wasNode) {
      try {
        await _nodeBridge.stop();
      } catch (_) {
        // Abaikan.
      }
    }
  }

  void _resetRunningState({required bool clearNodeExit}) {
    _nodeActive = false;
    _runningRuntime = null;
    _runningConfig = null;
    _runningWorkspaceId = null;
    _runningProjectName = null;
    _runningProfileName = null;
    _nodeLocalOrigin = null;
    _origins = const <String>[];
    if (clearNodeExit) {
      _lastNodeExitMessage = null;
      _lastNodeExitArgs = const <String, Object?>{};
    }
  }

  void _startNodePolling() {
    _nodePollTimer?.cancel();
    _nodePollTimer = Timer.periodic(
      const Duration(milliseconds: 600),
      (_) => unawaited(_pollNode()),
    );
    unawaited(_pollNode());
  }

  void _cancelNodePoll() {
    _nodePollTimer?.cancel();
    _nodePollTimer = null;
  }

  void _cancelNodeRecovery() {
    _nodeRecoveryTimer?.cancel();
    _nodeRecoveryTimer = null;
    _nodeRecoveryTicks = 0;
  }

  void _startNodeRecovery() {
    if (_disposed || _nodeStartSnapshot == null) {
      return;
    }
    _cancelNodeRecovery();
    _nodeRecoveryTimer = Timer.periodic(
      const Duration(milliseconds: 1500),
      (_) => unawaited(_pollNodeRecovery()),
    );
  }

  Future<void> _pollNodeRecovery() async {
    if (_pollingNodeRecovery || _disposed || _nodeActive) {
      return;
    }
    final snapshot = _nodeStartSnapshot;
    if (snapshot == null) {
      _cancelNodeRecovery();
      return;
    }
    // Polling lokal ringan; berhenti sendiri saat layanan pulih, user
    // menekan tombol, atau setelah ~10 menit.
    if (_nodeRecoveryTicks >= 400) {
      _cancelNodeRecovery();
      return;
    }
    _nodeRecoveryTicks += 1;
    _pollingNodeRecovery = true;
    try {
      final status = await _nodeBridge.status();
      if (_disposed || _nodeActive) {
        return;
      }
      if (!status.isAlive) {
        if (status.state != 'error' || status.error != 'service_unresponsive') {
          _cancelNodeRecovery();
        }
        return;
      }
      final rawLogs = await _nodeBridge.readLogs();
      if (_disposed || _nodeActive) {
        return;
      }
      _cancelNodeRecovery();
      _lastNodeExitMessage = null;
      _lastNodeExitArgs = const <String, Object?>{};
      _nodeActive = true;
      _logRuntime = DevServerRuntime.node;
      _lastNodeLogsRaw = rawLogs;
      _nodeLogs = _parseNodeLogs(rawLogs);
      _runningRuntime = DevServerRuntime.node;
      _runningConfig = snapshot.config;
      _runningWorkspaceId = snapshot.workspaceId;
      _runningProjectName = snapshot.projectName;
      _runningProfileName = snapshot.profileName;
      _nodeLocalOrigin = snapshot.localOrigin;
      _origins = snapshot.origins;
      _nodeStartSnapshot = null;
      _startNodePolling();
      _notify();
    } catch (_) {
      // Coba lagi pada tick berikutnya.
    } finally {
      _pollingNodeRecovery = false;
    }
  }

  Future<void> _pollNode() async {
    if (_pollingNode || _disposed || !_nodeActive) {
      return;
    }
    _pollingNode = true;
    try {
      final rawLogs = await _nodeBridge.readLogs();
      final status = await _nodeBridge.status();
      if (_disposed || !_nodeActive) {
        return;
      }
      var changed = false;
      if (rawLogs != _lastNodeLogsRaw) {
        _lastNodeLogsRaw = rawLogs;
        _nodeLogs = _parseNodeLogs(rawLogs);
        changed = true;
      }
      if (!status.isAlive) {
        _handleNodeStopped(status);
        return;
      }
      if (changed) {
        _notify();
      }
    } catch (_) {
      // Polling berikutnya mencoba lagi.
    } finally {
      _pollingNode = false;
    }
  }

  Future<void> _refreshNodeLogs() async {
    try {
      final rawLogs = await _nodeBridge.readLogs();
      _lastNodeLogsRaw = rawLogs;
      _nodeLogs = _parseNodeLogs(rawLogs);
    } catch (_) {
      // Biarkan log terakhir yang sudah tampil.
    }
  }

  List<String> _parseNodeLogs(String raw) {
    final normalized = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final lines = normalized.split('\n');
    if (lines.isNotEmpty && lines.last.isEmpty) {
      lines.removeLast();
    }
    if (lines.length > maxLogEntries) {
      return List<String>.unmodifiable(
        lines.sublist(lines.length - maxLogEntries),
      );
    }
    return List<String>.unmodifiable(lines);
  }

  void _handleNodeStopped(NodeRuntimeStatus status) {
    _cancelNodePoll();
    _resetRunningState(clearNodeExit: false);
    if (status.state == 'error') {
      if (status.error == 'service_unresponsive') {
        _lastNodeExitMessage =
            'Layanan Node.js tidak merespons. Izinkan Ncode berjalan di '
            'latar belakang (hapus optimasi baterai) lalu coba lagi.';
        _lastNodeExitArgs = const <String, Object?>{};
        // Proses :node bisa saja mulai terlambat (mis. ditunda sistem).
        // Tetap pantau status supaya UI pulih otomatis saat layanan hidup.
        if (_nodeStartSnapshot != null) {
          _startNodeRecovery();
        }
      } else {
        _nodeStartSnapshot = null;
        _lastNodeExitMessage = 'Node.js gagal dijalankan: {error}';
        _lastNodeExitArgs = <String, Object?>{
          'error': (status.error ?? '-').trim(),
        };
      }
    } else if (status.state == 'exited') {
      _nodeStartSnapshot = null;
      final crash = _nodeCrashDetail();
      final missingModule = _nodeMissingModule();
      if (crash != null) {
        _lastNodeExitMessage = 'Node.js crash: {detail}';
        _lastNodeExitArgs = <String, Object?>{'detail': crash};
      } else if (missingModule) {
        _lastNodeExitMessage =
            'Modul Node.js tidak ditemukan. Pastikan node_modules ada atau '
            'gunakan modul bawaan Node.';
        _lastNodeExitArgs = const <String, Object?>{};
      } else if (status.exitCode != null) {
        _lastNodeExitMessage = 'Node.js berhenti dengan kode {code}.';
        _lastNodeExitArgs = <String, Object?>{'code': status.exitCode};
      } else if (status.error == 'process_exit_without_code') {
        _lastNodeExitMessage =
            'Node.js berhenti tanpa kode keluar (process.exit atau crash).';
        _lastNodeExitArgs = const <String, Object?>{};
      } else {
        _lastNodeExitMessage = 'Node.js berhenti.';
        _lastNodeExitArgs = const <String, Object?>{};
      }
    } else {
      _nodeStartSnapshot = null;
      _lastNodeExitMessage = null;
      _lastNodeExitArgs = const <String, Object?>{};
    }
    _notify();
  }

  String? _nodeCrashDetail() {
    const marker = 'Node.js crash: ';
    for (final line in _nodeLogs.reversed) {
      final index = line.indexOf(marker);
      if (index >= 0) {
        final detail = line.substring(index + marker.length).trim();
        return detail.isEmpty ? null : detail;
      }
    }
    return null;
  }

  bool _nodeMissingModule() {
    const needles = <String>[
      'ERR_MODULE_NOT_FOUND',
      'MODULE_NOT_FOUND',
      "Cannot find package '",
      "Cannot find module '",
    ];
    for (final line in _nodeLogs.reversed.take(30)) {
      for (final needle in needles) {
        if (line.contains(needle)) {
          return true;
        }
      }
    }
    return false;
  }

  Future<void> clearLogs() async {
    if (_logRuntime == DevServerRuntime.node) {
      await _nodeBridge.clearLogs();
      _lastNodeLogsRaw = '';
      if (_nodeLogs.isNotEmpty) {
        _nodeLogs = const <String>[];
        _notify();
      }
      return;
    }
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

  Future<List<String>> _computeStaticOrigins(DevServer server) async {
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
    await _appendLanOrigins(
      origins,
      server.scheme,
      server.port,
    );
    return origins;
  }

  Future<List<String>> _computeNodeOrigins(DevServerConfig config) async {
    final origins = <String>['http://127.0.0.1:${config.port}'];
    if (!config.exposesToNetwork) {
      return origins;
    }
    if (config.bindMode == DevServerBindMode.custom) {
      final host = config.bindHostLabel;
      final lower = host.toLowerCase();
      if (host.isNotEmpty &&
          lower != '127.0.0.1' &&
          lower != 'localhost' &&
          lower != '::1') {
        origins.add('http://$host:${config.port}');
      }
      return origins;
    }
    await _appendLanOrigins(origins, 'http', config.port);
    return origins;
  }

  Future<void> _appendLanOrigins(
    List<String> origins,
    String scheme,
    int port,
  ) async {
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
        includeLinkLocal: false,
      );
      for (final interface in interfaces) {
        for (final address in interface.addresses) {
          final url = '$scheme://${address.address}:$port';
          if (!origins.contains(url)) {
            origins.add(url);
          }
        }
      }
    } catch (_) {
      // Tetap tampilkan localhost kalau daftar antarmuka gagal dibaca.
    }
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
    _cancelNodePoll();
    _cancelNodeRecovery();
    super.dispose();
  }
}
